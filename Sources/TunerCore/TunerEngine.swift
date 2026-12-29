// SPDX-License-Identifier: GPL-3.0-only
// Core DSP engine ported faithfully from org.billthefarmer.tuner.Tuner.Audio

import Foundation
import Accelerate

public struct MaximaEntry: Equatable {
    public var frequency: Double = 0.0
    public var reference: Double = 0.0
    public var note: Int = 0

    public init(frequency: Double = 0.0, reference: Double = 0.0, note: Int = 0) {
        self.frequency = frequency
        self.reference = reference
        self.note = note
    }
}

public struct TunerEngineConfiguration: Equatable {
    public var referenceFrequency: Double = 440.0
    public var temperamentRatios: [Double] = TemperamentLibrary.builtinRatios[TemperamentLibrary.equalIndex]
    public var key: Int = 0
    public var transpose: Int = 0
    public var filter: Bool = false
    public var downsample: Bool = false
    public var fundamentalFilter: Bool = false
    public var useNoteFilters: Bool = false
    public var noteFilter: [Bool] = Array(repeating: true, count: 12)
    public var octaveFilter: [Bool] = Array(repeating: true, count: 9)
    public var lock: Bool = false

    public init() {}
}

public struct TunerSnapshot: Equatable {
    public var sampleRate: Int = TunerEngine.rate
    public var signalLevel: Float = 0.0
    public var frequency: Double = 0.0
    public var nearest: Double = 0.0
    public var lower: Double = 0.0
    public var higher: Double = 0.0
    public var difference: Double = 0.0
    public var cents: Double = 0.0
    public var note: Int = 0
    public var count: Int = 0
    public var maxima: [MaximaEntry] = []
    public var fps: Double = Double(TunerEngine.rate) / Double(TunerEngine.samples)
    public var isLocked: Bool = false

    public init(
        sampleRate: Int = TunerEngine.rate,
        signalLevel: Float = 0.0,
        frequency: Double = 0.0,
        nearest: Double = 0.0,
        lower: Double = 0.0,
        higher: Double = 0.0,
        difference: Double = 0.0,
        cents: Double = 0.0,
        note: Int = 0,
        count: Int = 0,
        maxima: [MaximaEntry] = [],
        fps: Double = Double(TunerEngine.rate) / Double(TunerEngine.samples),
        isLocked: Bool = false
    ) {
        self.sampleRate = sampleRate
        self.signalLevel = signalLevel
        self.frequency = frequency
        self.nearest = nearest
        self.lower = lower
        self.higher = higher
        self.difference = difference
        self.cents = cents
        self.note = note
        self.count = count
        self.maxima = maxima
        self.fps = fps
        self.isLocked = isLocked
    }
}

public final class TunerEngine {
    public static let maximaCount = 8
    public static let oversample = 16
    public static let samples = 16384
    public static let range = samples * 7 / 16
    public static let step = samples / oversample
    public static let bufferSize = 4096
    public static let rate = 11025

    public static let octave = 12
    public static let equalTemperamentIndex = 8
    public static let aOffset = 9
    public static let c5Offset = 57
    public static let timerCount = 24
    public static let minimumMagnitude = 0.5
    public static let span = 0.6
    public static let margin = 60.0

    // Butterworth low-pass filter parameters ported verbatim from upstream
    public static let butterworthG = 3.023332184e+01
    public static let butterworthK = 0.9338478249

    public var config = TunerEngineConfiguration()

    // Audio buffers
    public private(set) var buffer: [Double]
    public private(set) var data: [Int16]
    public private(set) var sampleRate: Int = TunerEngine.rate

    // Spectrogram / FFT outputs
    public private(set) var xa: [Double]
    public private(set) var x2: [Double]
    public private(set) var x3: [Double]
    public private(set) var x4: [Double]
    public private(set) var x5: [Double]
    public private(set) var maxima: [MaximaEntry]
    public private(set) var signal: Float = 0.0

    // Output state
    public private(set) var lower: Double = 0.0
    public private(set) var higher: Double = 0.0
    public private(set) var nearest: Double = 0.0
    public private(set) var frequency: Double = 0.0
    public private(set) var difference: Double = 0.0
    public private(set) var cents: Double = 0.0
    public private(set) var fps: Double
    public private(set) var count: Int = 0
    public private(set) var note: Int = 0
    public private(set) var timer: Int = 0

    // Private computational state
    private var xp: [Double]
    private var xf: [Double]
    private var dx: [Double]
    private var xv: [Double] = [0.0, 0.0]
    private var yv: [Double] = [0.0, 0.0]
    private var fftReal: [Double]
    private var fftImag: [Double]
    private let fft: RealFFT
    private let peakDetect = PeakDetect()
    private var dmax: Double = 0.0
    private var expect: Double

    public init(sampleRate: Int = TunerEngine.rate) {
        self.sampleRate = sampleRate > 0 ? sampleRate : TunerEngine.rate
        self.buffer = [Double](repeating: 0.0, count: TunerEngine.samples)
        self.data = [Int16](repeating: 0, count: TunerEngine.step)
        self.xa = [Double](repeating: 0.0, count: TunerEngine.range)
        self.x2 = [Double](repeating: 0.0, count: TunerEngine.range / 2)
        self.x3 = [Double](repeating: 0.0, count: TunerEngine.range / 3)
        self.x4 = [Double](repeating: 0.0, count: TunerEngine.range / 4)
        self.x5 = [Double](repeating: 0.0, count: TunerEngine.range / 5)
        self.xp = [Double](repeating: 0.0, count: TunerEngine.range)
        self.xf = [Double](repeating: 0.0, count: TunerEngine.range)
        self.dx = [Double](repeating: 0.0, count: TunerEngine.range)
        self.fftReal = [Double](repeating: 0.0, count: TunerEngine.samples)
        self.fftImag = [Double](repeating: 0.0, count: TunerEngine.samples)
        self.maxima = Array(repeating: MaximaEntry(), count: TunerEngine.maximaCount)
        self.fft = RealFFT(size: TunerEngine.samples)
        self.fps = Double(self.sampleRate) / Double(TunerEngine.samples)
        self.expect = 2.0 * Double.pi * Double(TunerEngine.step) / Double(TunerEngine.samples)
    }

    public func resetState() {
        for i in 0..<TunerEngine.samples { buffer[i] = 0.0 }
        for i in 0..<TunerEngine.range {
            xa[i] = 0.0
            xp[i] = 0.0
            xf[i] = 0.0
            dx[i] = 0.0
        }
        for i in 0..<maxima.count { maxima[i] = MaximaEntry() }
        xv = [0.0, 0.0]
        yv = [0.0, 0.0]
        dmax = 0.0
        signal = 0.0
        lower = 0.0
        higher = 0.0
        nearest = 0.0
        frequency = 0.0
        difference = 0.0
        cents = 0.0
        count = 0
        note = 0
        timer = 0
        peakDetect.begin()
    }

    public func updateSampleRate(_ rate: Int) {
        let clamped = max(4000, min(96000, rate))
        sampleRate = clamped
        fps = Double(clamped) / Double(TunerEngine.samples)
        expect = 2.0 * Double.pi * Double(TunerEngine.step) / Double(TunerEngine.samples)
        resetState()
    }

    /// Process a chunk of PCM16 mono samples (preferred chunk size = `step` = 1024 samples).
    @discardableResult
    public func process(samples chunk: [Int16]) -> TunerSnapshot {
        guard !chunk.isEmpty else { return snapshot() }

        var offset = 0
        while offset < chunk.count {
            let take = min(TunerEngine.step, chunk.count - offset)
            let tailStart = TunerEngine.step - take
            for i in 0..<tailStart {
                data[i] = 0
            }
            for i in 0..<take {
                data[tailStart + i] = chunk[offset + i]
            }
            offset += take
            processSingleFrame()
        }
        return snapshot()
    }

    public func snapshot() -> TunerSnapshot {
        TunerSnapshot(
            sampleRate: sampleRate,
            signalLevel: signal,
            frequency: frequency,
            nearest: nearest,
            lower: lower,
            higher: higher,
            difference: difference,
            cents: cents,
            note: note,
            count: count,
            maxima: Array(maxima.prefix(count)),
            fps: fps,
            isLocked: config.lock
        )
    }

    /// Process exactly `step` samples in `data[0..<step]`, faithfully following Tuner.Audio.processAudio.
    public func processSingleFrame() {
        // Move the main data buffer up
        let stepCount = TunerEngine.step
        let totalSamples = TunerEngine.samples
        for i in 0..<(totalSamples - stepCount) {
            buffer[i] = buffer[i + stepCount]
        }

        // Max signal RMS & Butterworth filter
        var rm = 0.0
        let g = TunerEngine.butterworthG
        let k = TunerEngine.butterworthK
        for i in 0..<stepCount {
            xv[0] = xv[1]
            xv[1] = Double(data[i]) / g

            yv[0] = yv[1]
            yv[1] = (xv[0] + xv[1]) + (k * yv[0])

            buffer[(totalSamples - stepCount) + i] = config.filter ? yv[1] : Double(data[i])

            let v = Double(data[i]) / 32768.0
            rm += v * v
        }

        rm /= Double(stepCount)
        signal = Float(sqrt(rm))

        // Normalising value from previous frame maximum
        if dmax < 4096.0 {
            dmax = 4096.0
        }
        let norm = dmax
        dmax = 0.0

        // Copy data to FFT input arrays with Hann window
        for i in 0..<totalSamples {
            let mag = abs(buffer[i])
            if dmax < mag {
                dmax = mag
            }
            let window = 0.5 - 0.5 * cos(2.0 * Double.pi * Double(i) / Double(totalSamples))
            fftReal[i] = buffer[i] / norm * window
            fftImag[i] = 0.0
        }

        // Real-to-complex FFT
        fft.forward(real: &fftReal, imag: &fftImag)

        let range = TunerEngine.range
        let oversample = Double(TunerEngine.oversample)
        let ref = config.referenceFrequency

        if range > 1 {
            for i in 1..<range {
                let real = fftReal[i]
                let imag = fftImag[i]

                xa[i] = hypot(real, imag)

                // Phase-difference frequency refinement (exact upstream algorithm)
                let p = atan2(imag, real)
                var dp = xp[i] - p
                xp[i] = p
                dp -= Double(i) * expect

                var qpd = Int(dp / Double.pi)
                if qpd >= 0 {
                    qpd += qpd & 1
                } else {
                    qpd -= qpd & 1
                }
                dp -= Double.pi * Double(qpd)

                let df = oversample * dp / (2.0 * Double.pi)
                xf[i] = Double(i) * fps + df * fps

                dx[i] = xa[i] - xa[i - 1]
            }
        }

        // Downsample path (matching upstream)
        if config.downsample {
            for i in 0..<(range / 2) {
                var sum = 0.0
                for j in 0..<2 { sum += xa[(i * 2) + j] }
                x2[i] = sum
            }
            for i in 0..<(range / 3) {
                var sum = 0.0
                for j in 0..<3 { sum += xa[(i * 3) + j] }
                x3[i] = sum
            }
            for i in 0..<(range / 4) {
                var sum = 0.0
                for j in 0..<4 { sum += xa[(i * 4) + j] }
                x4[i] = sum
            }
            for i in 0..<(range / 5) {
                var sum = 0.0
                for j in 0..<5 { sum += xa[(i * 5) + j] }
                x5[i] = sum
            }

            for i in 1..<range {
                xa[i] *= (i < range / 2) ? x2[i] : 0.0
                xa[i] *= (i < range / 3) ? x3[i] : 0.0
                xa[i] *= (i < range / 4) ? x4[i] : 0.0
                xa[i] *= (i < range / 5) ? x5[i] : 0.0
                dx[i] = xa[i] - xa[i - 1]
            }
        }

        // Find maximum value and list of maxima
        var maxVal = 0.0
        count = 0
        var limit = range - 1
        let equalRatios = TemperamentLibrary.builtinRatios[TemperamentLibrary.equalIndex]
        let activeTemperRatios = config.temperamentRatios.count >= 12
            ? config.temperamentRatios
            : equalRatios

        if limit > 1 {
            var idx = 1
            while idx < limit {
                let denom = max(xf[idx], 1e-9)
                let cf = -12.0 * log2(ref / denom)
                guard cf.isFinite else {
                    idx += 1
                    continue
                }
                let roundedCF = cf.rounded()
                guard roundedCF > -200.0 && roundedCF < 200.0 else {
                    idx += 1
                    continue
                }
                let candidateNote = Int(roundedCF) + TunerEngine.c5Offset
                if candidateNote < 0 {
                    idx += 1
                    continue
                }

                // Fundamental filter
                if config.fundamentalFilter && count > 0 &&
                    ((candidateNote % TunerEngine.octave) != (maxima[0].note % TunerEngine.octave)) {
                    idx += 1
                    continue
                }

                // Note/octave filter
                if config.useNoteFilters {
                    let n = candidateNote % TunerEngine.octave
                    let o = candidateNote / TunerEngine.octave
                    if o >= config.octaveFilter.count {
                        idx += 1
                        continue
                    }
                    if !config.noteFilter[n] || !config.octaveFilter[o] {
                        idx += 1
                        continue
                    }
                }

                // Find maximum value
                if xa[idx] > maxVal {
                    maxVal = xa[idx]
                    frequency = xf[idx]
                }

                // Maxima detection when unlocked
                if !config.lock && count < TunerEngine.maximaCount &&
                    xa[idx] > TunerEngine.minimumMagnitude &&
                    xa[idx] > (maxVal / 4.0) &&
                    dx[idx] > 0.0 && dx[idx + 1] < 0.0 {
                    maxima[count].frequency = xf[idx]
                    maxima[count].note = candidateNote
                    let adjust = TemperamentLibrary.adjustmentRatio(
                        noteNumber: candidateNote,
                        key: config.key,
                        temperRatios: activeTemperRatios,
                        equalRatios: equalRatios
                    )
                    maxima[count].reference = ref * pow(2.0, roundedCF / 12.0) * adjust

                    // Set limit to octave above (dynamic limit matching upstream Java for-loop)
                    if !config.downsample && limit > idx * 2 {
                        limit = max(idx * 2 - 1, 1)
                    }

                    count += 1
                }
                idx += 1
            }
        }

        // Update peak detect
        peakDetect.add(maxVal)

        var found = false
        if maxVal > TunerEngine.minimumMagnitude {
            found = true

            if !config.downsample && count > 0 {
                frequency = maxima[0].frequency
            }

            let denom = max(frequency, 1e-9)
            var cf = -12.0 * log2(ref / denom)
            if !cf.isFinite || cf.isNaN {
                cf = 0.0
                found = false
            }

            let safeRounded = (cf.rounded() > -200.0 && cf.rounded() < 200.0) ? cf.rounded() : 0.0
            var newNote = Int(safeRounded) + TunerEngine.c5Offset
            if newNote < 0 {
                newNote = 0
                found = false
            }
            note = newNote

            let adjust = TemperamentLibrary.adjustmentRatio(
                noteNumber: newNote,
                key: config.key,
                temperRatios: activeTemperRatios,
                equalRatios: equalRatios
            )
            let roundedCents = safeRounded
            nearest = ref * pow(2.0, roundedCents / 12.0) * adjust
            lower = ref * pow(2.0, (roundedCents - TunerEngine.span) / 12.0) * adjust
            higher = ref * pow(2.0, (roundedCents + TunerEngine.span) / 12.0) * adjust

            // Find nearest maximum to reference note
            var df = 1000.0
            if count > 0 {
                for i in 0..<count {
                    let dist = abs(maxima[i].frequency - nearest)
                    if dist < df {
                        df = dist
                        frequency = maxima[i].frequency
                    }
                }
            }

            // Cents relative to reference note
            var computedCents = -12.0 * log2(nearest / frequency) * 100.0
            if computedCents.isNaN || computedCents.isInfinite {
                computedCents = 0.0
                found = false
            }
            if abs(computedCents) > TunerEngine.margin {
                computedCents = 0.0
                found = false
            }
            cents = computedCents
            difference = frequency - nearest
        }

        if found {
            timer = 0
        } else if !config.lock {
            if timer > TunerEngine.timerCount {
                difference = 0.0
                frequency = 0.0
                nearest = 0.0
                higher = 0.0
                lower = 0.0
                cents = 0.0
                count = 0
                note = 0
            }
        }

        timer += 1
    }

    /// Format single or multiple note results matching upstream Tuner.Audio.copyToClipboard.
    public func formattedClipboardText() -> String {
        let notes = ["C", "C", "D", "E", "E", "F", "F", "G", "A", "A", "B", "B"]
        let sharps = ["", "\u{266F}", "", "\u{266D}", "", "", "\u{266F}", "", "\u{266D}", "", "\u{266D}", ""]
        let transpose = config.transpose
        let octave = TunerEngine.octave

        func lineFor(noteNum: Int, refF: Double, freqF: Double, centsVal: Double, diffVal: Double) -> String {
            let nIdx = ((noteNum - transpose + octave) % octave + octave) % octave
            let oct = (noteNum - transpose) / octave
            return String(
                format: "%@%@%d\t%+5.2f\u{00A2}\t%4.2fHz\t%4.2fHz\t%+5.2fHz\n",
                notes[nIdx], sharps[nIdx], oct, centsVal, refF, freqF, diffVal
            )
        }

        var text = ""
        if config.lock && false {
            // Locked display keeps previous state; handled by caller using snapshot
        }
        for i in 0..<count {
            let c = -12.0 * log2(maxima[i].reference / maxima[i].frequency) * 100.0
            if c.isNaN || c.isInfinite { continue }
            text += lineFor(
                noteNum: maxima[i].note,
                refF: maxima[i].reference,
                freqF: maxima[i].frequency,
                centsVal: c,
                diffVal: maxima[i].reference - maxima[i].frequency
            )
        }
        return text
    }

    public func formattedClipboardText(for snapshot: TunerSnapshot, multiple: Bool) -> String {
        let notes = ["C", "C", "D", "E", "E", "F", "F", "G", "A", "A", "B", "B"]
        let sharps = ["", "\u{266F}", "", "\u{266D}", "", "", "\u{266F}", "", "\u{266D}", "", "\u{266D}", ""]
        let transpose = config.transpose
        let octave = TunerEngine.octave

        func lineFor(noteNum: Int, refF: Double, freqF: Double, centsVal: Double, diffVal: Double) -> String {
            let nIdx = ((noteNum - transpose + octave) % octave + octave) % octave
            let oct = (noteNum - transpose) / octave
            return String(
                format: "%@%@%d\t%+5.2f\u{00A2}\t%4.2fHz\t%4.2fHz\t%+5.2fHz\n",
                notes[nIdx], sharps[nIdx], oct, centsVal, refF, freqF, diffVal
            )
        }

        if multiple && snapshot.count > 0 {
            var text = ""
            for i in 0..<snapshot.count {
                let m = snapshot.maxima[i]
                let c = -12.0 * log2(m.reference / m.frequency) * 100.0
                if c.isNaN || c.isInfinite { continue }
                text += lineFor(
                    noteNum: m.note,
                    refF: m.reference,
                    freqF: m.frequency,
                    centsVal: c,
                    diffVal: m.reference - m.frequency
                )
            }
            return text
        }

        return lineFor(
            noteNum: snapshot.note,
            refF: snapshot.nearest,
            freqF: snapshot.frequency,
            centsVal: snapshot.cents,
            diffVal: snapshot.difference
        )
    }
}
