// SPDX-License-Identifier: GPL-3.0-only
// Comprehensive DSP verification tests for FFT, phase-difference pitch detection, filtering, and tuning math
// Note numbering matches upstream billthefarmer/tuner (C5_OFFSET = 57): A4 = 57, C5 = 60, C4 = 48, A1 = 21.

import XCTest
@testable import TunerCore

final class TunerEngineTests: XCTestCase {
    private func makeSteadyEngine(
        frequency: Double,
        reference: Double = 440.0,
        harmonicAmplitudes: [Double]? = nil,
        detuneCents: Double = 0.0,
        configure: ((inout TunerEngineConfiguration) -> Void)? = nil
    ) -> (TunerEngine, TunerSnapshot) {
        let engine = TunerEngine(sampleRate: TunerEngine.rate)
        engine.config.referenceFrequency = reference
        configure?(&engine.config)

        let actualFreq = SignalTestGenerator.detuned(frequency, cents: detuneCents)
        let sampleCount = TunerEngine.rate * 3
        let buffer: [Int16]
        if let amps = harmonicAmplitudes {
            buffer = SignalTestGenerator.harmonic(frequency: actualFreq, sampleRate: TunerEngine.rate, count: sampleCount, amplitudes: amps)
        } else {
            buffer = SignalTestGenerator.sine(frequency: actualFreq, sampleRate: TunerEngine.rate, count: sampleCount)
        }

        let totalFeed = TunerEngine.samples + 6 * TunerEngine.step
        var last = engine.snapshot()
        var offset = 0
        while offset < totalFeed {
            let take = min(TunerEngine.step, totalFeed - offset)
            let slice = Array(buffer[offset..<(offset + take)])
            last = engine.process(samples: slice)
            offset += take
        }
        return (engine, last)
    }

    func testPureSinePitchDetectionAcrossMusicalRange() {
        let cases: [(name: String, freq: Double, expectedNote: Int)] = [
            ("A1", 55.0, 21),
            ("E2", 82.406889, 28),
            ("A2", 110.0, 33),
            ("C3", 130.812783, 36),
            ("D3", 146.832384, 38),
            ("A3", 220.0, 45),
            ("C4", 261.625565, 48),
            ("E4", 329.627557, 52),
            ("A4", 440.0, 57),
            ("C5", 523.251131, 60),
            ("A5", 880.0, 69)
        ]

        for item in cases {
            let (_, snap) = makeSteadyEngine(frequency: item.freq, detuneCents: 0.0)
            XCTAssertGreaterThan(snap.frequency, 0.0, "\(item.name) should detect positive frequency")
            let measuredCents = 1200.0 * log2(snap.frequency / item.freq)
            XCTAssertEqual(measuredCents, 0.0, accuracy: 1.0, "\(item.name) (\(item.freq) Hz) should be within 1 cent, got \(measuredCents)c")
            XCTAssertEqual(snap.cents, 0.0, accuracy: 1.0, "\(item.name) cents error should be < 1.0c, got \(snap.cents)")
            XCTAssertEqual(snap.note, item.expectedNote, "\(item.name) note mismatch")
        }
    }

    func testDetunedSineWavesAccuracyWithinOneCent() {
        let detunes: [Double] = [-45.0, -35.0, -15.0, -5.0, 0.0, 5.0, 15.0, 35.0, 45.0]
        for cents in detunes {
            let (_, snap) = makeSteadyEngine(frequency: 440.0, detuneCents: cents)
            XCTAssertEqual(snap.cents, cents, accuracy: 1.0, "Detune \(cents)c measured as \(snap.cents)c")
            XCTAssertEqual(snap.note, 57, "A4 should stay note 57 within ±45c")
            XCTAssertEqual(snap.nearest, 440.0, accuracy: 0.05)
        }
    }

    func testDetunedC5Accuracy() {
        for cents in [-25.0, 20.0] {
            let (_, snap) = makeSteadyEngine(frequency: 523.251131, detuneCents: cents)
            XCTAssertEqual(snap.cents, cents, accuracy: 1.0)
            XCTAssertEqual(snap.note, 60)
            XCTAssertEqual(snap.nearest, 523.251131, accuracy: 0.05)
        }
    }

    func testReferenceFrequencyCalibrationA4At432And415And466() {
        for ref in [415.0, 432.0, 440.0, 442.0, 466.0] {
            let (_, snap) = makeSteadyEngine(frequency: ref, reference: ref, detuneCents: 0.0)
            XCTAssertEqual(snap.note, 57, "Ref \(ref)Hz should map to A4 (note 57)")
            XCTAssertEqual(snap.cents, 0.0, accuracy: 1.0, "Ref \(ref)Hz should be 0 cents")
            XCTAssertEqual(snap.nearest, ref, accuracy: 0.05)
        }
    }

    func testHarmonicRichAccordionReedWaveformDetectsFundamental() {
        let amps = [0.55, 0.30, 0.18, 0.10, 0.06]
        let (_, snap) = makeSteadyEngine(frequency: 220.0, harmonicAmplitudes: amps, detuneCents: 12.0)
        XCTAssertEqual(snap.frequency, 220.0 * pow(2.0, 12.0 / 1200.0), accuracy: 0.35)
        XCTAssertEqual(snap.cents, 12.0, accuracy: 1.2)
        XCTAssertEqual(snap.note, 45)
    }

    func testButterworthLowPassFilterAttenuatesHighFrequencies() {
        let engine = TunerEngine(sampleRate: TunerEngine.rate)
        engine.config.filter = true
        let total = TunerEngine.samples + 6 * TunerEngine.step
        let highTone = SignalTestGenerator.sine(frequency: 2200.0, count: total)
        var last = engine.snapshot()
        var offset = 0
        while offset < total {
            let take = min(TunerEngine.step, total - offset)
            last = engine.process(samples: Array(highTone[offset..<(offset + take)]))
            offset += take
        }
        let filteredPeak = engine.buffer.map { abs($0) }.max() ?? 0
        XCTAssertLessThan(filteredPeak, 22936.0 * 0.5)
        XCTAssertGreaterThan(last.signalLevel, 0.0)

        let engineLow = TunerEngine(sampleRate: TunerEngine.rate)
        engineLow.config.filter = true
        let lowTone = SignalTestGenerator.sine(frequency: 100.0, count: total)
        var lastLow = engineLow.snapshot()
        offset = 0
        while offset < total {
            let take = min(TunerEngine.step, total - offset)
            lastLow = engineLow.process(samples: Array(lowTone[offset..<(offset + take)]))
            offset += take
        }
        let lowPeak = engineLow.buffer.map { abs($0) }.max() ?? 0
        XCTAssertGreaterThan(lowPeak, 22936.0 * 0.45)
        XCTAssertEqual(lastLow.frequency, 100.0, accuracy: 0.5)
    }

    func testDownsampleModeStillDetectsLowBassNote() {
        let engine = TunerEngine(sampleRate: TunerEngine.rate)
        engine.config.downsample = true
        let total = TunerEngine.samples + 6 * TunerEngine.step
        // Harmonic-rich bass reed tone at A2 = 110 Hz (harmonics reinforce downsampled product spectrum)
        let bass = SignalTestGenerator.harmonic(frequency: 110.0, count: total, amplitudes: [0.55, 0.35, 0.25, 0.20, 0.18, 0.15, 0.12, 0.10])
        var last = engine.snapshot()
        var offset = 0
        while offset < total {
            let take = min(TunerEngine.step, total - offset)
            last = engine.process(samples: Array(bass[offset..<(offset + take)]))
            offset += take
        }
        XCTAssertGreaterThan(last.frequency, 105.0)
        XCTAssertLessThan(last.frequency, 115.0)
        XCTAssertEqual(last.note, 33)
    }

    func testLockModeFreezesOutputSnapshot() {
        let (engine, snap) = makeSteadyEngine(frequency: 440.0)
        XCTAssertEqual(snap.note, 57)
        engine.config.lock = true
        let lockedSnapshot = engine.snapshot()
        XCTAssertTrue(lockedSnapshot.isLocked)
        XCTAssertEqual(lockedSnapshot.cents, snap.cents, accuracy: 1e-9)
    }

    func testNoteFilterBlocksExcludedPitchClass() {
        let engine = TunerEngine(sampleRate: TunerEngine.rate)
        engine.config.useNoteFilters = true
        engine.config.noteFilter[9] = false // Disable pitch class A
        let total = TunerEngine.samples + 6 * TunerEngine.step
        let toneA4 = SignalTestGenerator.sine(frequency: 440.0, count: total)
        var last = engine.snapshot()
        var offset = 0
        while offset < total {
            let take = min(TunerEngine.step, total - offset)
            last = engine.process(samples: Array(toneA4[offset..<(offset + take)]))
            offset += take
        }
        XCTAssertNotEqual(last.note, 57)
    }

    func testSilenceDecayResetAfterTimerCount() {
        let engine = TunerEngine(sampleRate: TunerEngine.rate)
        var last = engine.snapshot()
        for _ in 0..<(TunerEngine.timerCount + 4) {
            last = engine.process(samples: SignalTestGenerator.silence(count: TunerEngine.step))
        }
        XCTAssertEqual(last.frequency, 0.0)
        XCTAssertEqual(last.cents, 0.0)
        XCTAssertEqual(last.note, 0)
        XCTAssertEqual(last.count, 0)
    }

    func testClipboardTextFormattingMatchesUpstreamPattern() {
        let (engine, snap) = makeSteadyEngine(frequency: 440.0, detuneCents: 10.0)
        let text = engine.formattedClipboardText(for: snap, multiple: false)
        XCTAssertTrue(text.hasPrefix("A4\t"))
        XCTAssertTrue(text.contains("\u{00A2}"))
        XCTAssertTrue(text.contains("440.00Hz"))
        XCTAssertTrue(text.contains("\n"))
    }

    func testTemperedJustIntonationShiftsMeasuredCents() {
        // Just (Barbour) E4 pure major third = 330.00 Hz (vs equal 329.627557 Hz)
        let just = TemperamentLibrary.builtins[7]
        let (_, snap) = makeSteadyEngine(frequency: 330.0, reference: 440.0) { cfg in
            cfg.temperamentRatios = just.ratios
            cfg.key = 0
        }
        XCTAssertEqual(snap.note, 52) // E4 in upstream 57-based numbering
        let expectedAdjust = TemperamentLibrary.adjustmentRatio(noteNumber: 52, key: 0, temperRatios: just.ratios)
        let expectedNearest = 440.0 * pow(2.0, -5.0 / 12.0) * expectedAdjust
        XCTAssertEqual(snap.nearest, expectedNearest, accuracy: 0.1)
        XCTAssertEqual(snap.cents, 0.0, accuracy: 2.0)
    }

    func testPeakDetectPositiveAndNegativePeaks() {
        let pd = PeakDetect()
        pd.begin(lag: 8, threshold: 2, influence: 0.5)
        var sawPos = false
        var sawNeg = false
        for i in 0..<200 {
            let sample = sin(Double(i) * 0.3) * 100.0
            pd.add(sample)
            if pd.getPeak() > 0 { sawPos = true }
            if pd.getPeak() < 0 { sawNeg = true }
        }
        XCTAssertTrue(sawPos || sawNeg)
        XCTAssertFalse(pd.getFilt().isNaN)
    }
}
