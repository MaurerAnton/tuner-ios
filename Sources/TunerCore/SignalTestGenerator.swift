// SPDX-License-Identifier: GPL-3.0-only
// Deterministic synthetic audio signal generators for DSP verification and Simulator fallback

import Foundation

public enum SignalTestGenerator {
    /// Generate `count` PCM16 mono samples of a pure sine wave at `frequency` Hz.
    public static func sine(
        frequency: Double,
        sampleRate: Int = TunerEngine.rate,
        count: Int,
        amplitude: Double = 0.7,
        phaseOffset: Double = 0.0
    ) -> [Int16] {
        var samples = [Int16](repeating: 0, count: count)
        let twoPiF = 2.0 * Double.pi * frequency
        let sr = Double(sampleRate)
        for i in 0..<count {
            let t = Double(i) / sr
            let v = amplitude * sin(twoPiF * t + phaseOffset)
            samples[i] = Int16(max(-32767.0, min(32767.0, v * 32767.0)))
        }
        return samples
    }

    /// Generate a harmonically rich tone (accordion / reed-like harmonic series) at `frequency` Hz.
    public static func harmonic(
        frequency: Double,
        sampleRate: Int = TunerEngine.rate,
        count: Int,
        amplitudes: [Double] = [0.55, 0.30, 0.18, 0.10, 0.06],
        phaseOffset: Double = 0.0
    ) -> [Int16] {
        var samples = [Int16](repeating: 0, count: count)
        let sr = Double(sampleRate)
        for i in 0..<count {
            let t = Double(i) / sr
            var sum = 0.0
            for (hIdx, amp) in amplitudes.enumerated() {
                let harmonicNumber = Double(hIdx + 1)
                sum += amp * sin(2.0 * Double.pi * frequency * harmonicNumber * t + phaseOffset)
            }
            let clamped = max(-0.95, min(0.95, sum))
            samples[i] = Int16(clamped * 32767.0)
        }
        return samples
    }

    /// Generate silence (zeros).
    public static func silence(count: Int) -> [Int16] {
        [Int16](repeating: 0, count: count)
    }

    /// Generate deterministic white noise scaled by `amplitude`.
    public static func deterministicNoise(
        count: Int,
        amplitude: Double = 0.05,
        seed: UInt64 = 0x123456789ABCDEF
    ) -> [Int16] {
        var state = seed
        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            // xorshift64
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            let u = Double(state & 0xFFFF) / Double(0xFFFF)
            let bipolar = (u * 2.0) - 1.0
            samples[i] = Int16(max(-32767.0, min(32767.0, bipolar * amplitude * 32767.0)))
        }
        return samples
    }

    /// Convert an exact musical frequency to a detuned frequency by `cents`.
    public static func detuned(_ baseFrequency: Double, cents: Double) -> Double {
        baseFrequency * pow(2.0, cents / 1200.0)
    }

    /// Feed enough chunks into a `TunerEngine` for steady-state phase-difference convergence.
    public static func feedSteadyState(
        engine: TunerEngine,
        samples: [Int16],
        warmupFrames: Int = 10
    ) -> TunerSnapshot {
        let step = TunerEngine.step
        let framesNeeded = max(warmupFrames * step, TunerEngine.samples + 4 * step)
        var idx = 0
        var lastSnapshot = engine.snapshot()
        while idx < framesNeeded {
            let chunkSize = min(step, framesNeeded - idx)
            let start = idx % max(1, samples.count)
            var chunk = [Int16](repeating: 0, count: chunkSize)
            for j in 0..<chunkSize {
                chunk[j] = samples[(start + j) % samples.count]
            }
            lastSnapshot = engine.process(samples: chunk)
            idx += chunkSize
        }
        return lastSnapshot
    }
}
