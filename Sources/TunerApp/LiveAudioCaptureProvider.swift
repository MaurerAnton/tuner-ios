// SPDX-License-Identifier: GPL-3.0-only
// Real AVFoundation microphone capture provider with 11025 Hz mono conversion and permission handling

import Foundation
import AVFoundation
import TunerCore

public final class LiveAudioCaptureProvider: NSObject, AudioCaptureProvider {
    public var onSamples: (([Int16], Int) -> Void)?
    public var onError: ((AudioCaptureError) -> Void)?
    public private(set) var isRunning: Bool = false
    public var inputSource: Int = 0 {
        didSet {
            guard oldValue != inputSource, isRunning else { return }
            stop()
            try? start()
        }
    }

    private let engine = AVAudioEngine()
    private let targetSampleRate: Double = Double(TunerEngine.rate)
    private var converter: AVAudioConverter?
    private var tapInstalled = false
    private let processingQueue = DispatchQueue(label: "com.maureranton.tuner.live-audio", qos: .userInteractive)

    public override init() {
        super.init()
    }

    @MainActor
    public func requestPermissionIfNeeded(completion: @escaping @MainActor (Bool) -> Void) {
        Self.requestPermission { granted in
            Task { @MainActor in
                completion(granted)
            }
        }
    }

    /// Maps upstream `pref_input` (0=Default, 1=Mic, 5=Camcorder, 9=Unprocessed) to AVAudioSession mode & options.
    public static func audioSessionMode(for inputSource: Int) -> (mode: AVAudioSession.Mode, options: AVAudioSession.CategoryOptions) {
        switch inputSource {
        case 5: // Camcorder
            return (.videoRecording, [.allowBluetooth])
        case 9: // Unprocessed (raw measurement without Bluetooth HFP preprocessing)
            return (.measurement, [])
        case 1: // Mic
            return (.measurement, [.allowBluetooth])
        default: // 0: Default
            return (.default, [.allowBluetooth])
        }
    }

    public func start() throws {
        guard !isRunning else { return }

        let session = AVAudioSession.sharedInstance()
        let config = Self.audioSessionMode(for: inputSource)
        try session.setCategory(.record, mode: config.mode, options: config.options)
        try session.setPreferredSampleRate(targetSampleRate)
        try session.setActive(true, options: [])

        let inputNode = engine.inputNode
        let inputFormat = inputNode.inputFormat(forBus: 0)
        guard inputFormat.channelCount > 0, inputFormat.sampleRate > 0 else {
            throw AudioCaptureError.inputUnavailable
        }
        guard let outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: targetSampleRate,
            channels: 1,
            interleaved: true
        ) else {
            throw AudioCaptureError.invalidFormat
        }
        guard let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else {
            throw AudioCaptureError.engineInitializationFailed("Unable to create AVAudioConverter")
        }
        self.converter = converter

        inputNode.removeTap(onBus: 0)
        let bufferSize: AVAudioFrameCount = 1024
        inputNode.installTap(onBus: 0, bufferSize: bufferSize, format: inputFormat) { [weak self] buffer, _ in
            self?.convertAndDeliver(buffer: buffer, outputFormat: outputFormat)
        }
        tapInstalled = true

        engine.prepare()
        do {
            try engine.start()
        } catch {
            if tapInstalled {
                inputNode.removeTap(onBus: 0)
                tapInstalled = false
            }
            throw AudioCaptureError.engineInitializationFailed(error.localizedDescription)
        }
        isRunning = true
    }

    public func stop() {
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if engine.isRunning {
            engine.stop()
        }
        isRunning = false
        converter = nil
    }

    private func convertAndDeliver(buffer: AVAudioPCMBuffer, outputFormat: AVAudioFormat) {
        guard let converter = converter else { return }
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let outputCapacity = AVAudioFrameCount(max(1.0, Double(buffer.frameLength) * ratio))
        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: outputCapacity) else {
            return
        }

        var error: NSError?
        var inputProvided = false
        converter.convert(to: outBuffer, error: &error) { _, outStatus in
            if inputProvided {
                outStatus.pointee = .noDataNow
                return nil
            }
            inputProvided = true
            outStatus.pointee = .haveData
            return buffer
        }

        if let error = error {
            onError?(.engineInitializationFailed(error.localizedDescription))
            return
        }

        let frameLength = Int(outBuffer.frameLength)
        guard frameLength > 0, let int16Channel = outBuffer.int16ChannelData?[0] else {
            return
        }
        let samples = Array(UnsafeBufferPointer(start: int16Channel, count: frameLength))
        onSamples?(samples, Int(outputFormat.sampleRate))
    }

    public static func requestPermission(completion: @escaping (Bool) -> Void) {
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async {
                    completion(granted)
                }
            }
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                DispatchQueue.main.async {
                    completion(granted)
                }
            }
        }
    }
}
