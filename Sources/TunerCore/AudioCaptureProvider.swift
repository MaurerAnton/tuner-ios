// SPDX-License-Identifier: GPL-3.0-only
// Audio capture abstraction bridging AVFoundation microphone input to TunerCore & enabling test doubles

import Foundation

public enum AudioCaptureError: Error, LocalizedError, Equatable {
    case permissionDenied
    case engineInitializationFailed(String)
    case inputUnavailable
    case invalidFormat

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Microphone permission was denied. Enable microphone access in Settings to measure live audio."
        case .engineInitializationFailed(let detail):
            return "Audio input could not be initialized: \(detail)"
        case .inputUnavailable:
            return "No microphone input is currently available on this device."
        case .invalidFormat:
            return "Audio input format is unsupported at the required sample rate."
        }
    }
}

public protocol AudioCaptureProvider: AnyObject {
    var onSamples: (([Int16], Int) -> Void)? { get set }
    var onError: ((AudioCaptureError) -> Void)? { get set }
    var isRunning: Bool { get }
    var inputSource: Int { get set }

    @MainActor
    func requestPermissionIfNeeded(completion: @escaping @MainActor (Bool) -> Void)
    func start() throws
    func stop()
}

public extension AudioCaptureProvider {
    @MainActor
    func requestPermissionIfNeeded(completion: @escaping @MainActor (Bool) -> Void) {
        completion(true)
    }
}

/// Deterministic synthetic provider for Simulator, UI tests, and previews.
/// Cycles through a realistic musical test signal (A4 = 440 Hz or configured frequency) so
/// all displays (Scope, Spectrum, Display, Strobe, Staff, Meter, SignalView) animate smoothly.
public final class SyntheticAudioCaptureProvider: AudioCaptureProvider {
    public var onSamples: (([Int16], Int) -> Void)?
    public var onError: ((AudioCaptureError) -> Void)?
    public private(set) var isRunning: Bool = false
    public var inputSource: Int = 0

    public var frequency: Double
    public var harmonicMix: [Double]
    public var amplitude: Double
    public let sampleRate: Int
    public let frameIntervalMilliseconds: Int

    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "com.maureranton.tuner.synthetic-audio", qos: .userInteractive)
    private var phaseAccumulator: Double = 0.0
    private var frameIndex: Int = 0

    public init(
        frequency: Double = 440.0,
        sampleRate: Int = TunerEngine.rate,
        amplitude: Double = 0.55,
        harmonicMix: [Double] = [0.72, 0.16, 0.08, 0.04],
        frameIntervalMilliseconds: Int = 92
    ) {
        self.frequency = frequency
        self.sampleRate = sampleRate
        self.amplitude = amplitude
        self.harmonicMix = harmonicMix
        self.frameIntervalMilliseconds = max(40, frameIntervalMilliseconds)
    }

    public func start() throws {
        guard !isRunning else { return }
        isRunning = true
        // Prime a full FFT window plus overlap frames so pitch lock settles immediately
        for _ in 0..<(TunerEngine.oversample + 2) {
            emitFrame()
        }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .milliseconds(frameIntervalMilliseconds), repeating: .milliseconds(frameIntervalMilliseconds))
        timer.setEventHandler { [weak self] in
            self?.emitFrame()
        }
        self.timer = timer
        timer.resume()
    }

    public func stop() {
        isRunning = false
        timer?.cancel()
        timer = nil
    }

    public func emitFrame() {
        guard isRunning else { return }
        let count = TunerEngine.step
        let sr = Double(sampleRate)
        // Slight slow vibrato (+-1.5 cents) for visible needle/strobe life using phase-continuous integration
        let vibratoCents = sin(Double(frameIndex) * 0.25) * 1.5
        let currentFreq = frequency * pow(2.0, vibratoCents / 1200.0)
        let phaseStep = 2.0 * Double.pi * currentFreq / sr
        frameIndex += 1

        var chunk = [Int16](repeating: 0, count: count)
        var phase = phaseAccumulator
        for i in 0..<count {
            var sum = 0.0
            for (hIdx, amp) in harmonicMix.enumerated() {
                let h = Double(hIdx + 1)
                sum += amp * sin(phase * h)
            }
            let clamped = max(-0.95, min(0.95, sum * amplitude))
            chunk[i] = Int16(clamped * 32767.0)
            phase += phaseStep
        }
        phaseAccumulator = phase.truncatingRemainder(dividingBy: 2.0 * Double.pi)
        onSamples?(chunk, sampleRate)
    }
}
