// SPDX-License-Identifier: GPL-3.0-only
// Pure layout & geometry calculations ported from Staff, Scope, Spectrum, Strobe, Meter, SignalView

import Foundation

public struct StaffNoteLayout: Equatable {
    public let noteNumber: Int
    public let index: Int
    public let originalOctave: Int
    public let wrappedOctave: Int
    public let scaleOffset: Int
    public let accidentalKind: Int  // 0 = natural, 1 = sharp, 2 = flat
    public let dxInLineWidths: Double
    public let dyInLineHeights: Double

    public static let natural = 0
    public static let sharp = 1
    public static let flat = 2

    public static let accidentals: [Int] = [
        natural, sharp, natural, flat, natural, natural,
        sharp, natural, flat, natural, flat, natural
    ]

    public static let scaleOffsets: [Int] = [
        0, 0, 1, 2, 2, 3,
        3, 4, 5, 5, 6, 6
    ]

    /// Compute exact Staff note position matching upstream `Staff.onDraw` logic.
    public static func compute(noteNumber: Int, transpose: Int) -> StaffNoteLayout {
        let octaveUnit = 12
        let note = noteNumber - transpose
        let index = ((note + octaveUnit) % octaveUnit + octaveUnit) % octaveUnit
        let originalOctave = note / octaveUnit
        var octave = originalOctave

        // Wrap top two octaves
        if octave >= 6 {
            octave -= 2
        }
        // Wrap C0 (and C#0)
        else if octave == 0 && index <= 1 {
            octave += 4
        }
        // Wrap bottom two octaves
        else if octave <= 1 || (octave == 2 && index <= 1) {
            octave += 2
        }

        let scaleOffset = scaleOffsets[index]
        let dx = (Double(octave) * 3.5) + (Double(scaleOffset) * 0.5)
        let dy = (Double(octave) * 3.5) + (Double(scaleOffset) * 0.5)

        return StaffNoteLayout(
            noteNumber: noteNumber,
            index: index,
            originalOctave: originalOctave,
            wrappedOctave: octave,
            scaleOffset: scaleOffset,
            accidentalKind: accidentals[index],
            dxInLineWidths: dx,
            dyInLineHeights: dy
        )
    }
}

public struct ScopeTraceGeometry {
    /// Compute zero-crossing sync index `n` from PCM short buffer matching upstream `Scope.drawTrace`.
    public static func findSyncIndex(data: [Int16]) -> Int {
        guard data.count > 1 else { return 0 }
        var maxdx: Int32 = 0
        var n = 0
        for i in 1..<data.count {
            let dx = Int32(data[i]) - Int32(data[i - 1])
            if maxdx < dx {
                maxdx = dx
                n = i
            }
            if maxdx > 0 && dx < 0 {
                break
            }
        }
        return n
    }

    /// Compute normalized points (x in 0...1, y in -1...1) for scope drawing.
    public static func normalizedPoints(
        data: [Int16],
        syncIndex: Int,
        maxNormalize: Double = 4096.0
    ) -> [(x: Double, y: Double)] {
        guard data.count > syncIndex + 1 else { return [] }
        let available = data.count - syncIndex
        var peak: Double = max(4096.0, maxNormalize)
        for i in 0..<available {
            let v = abs(Double(data[syncIndex + i]))
            if v > peak { peak = v }
        }
        var points: [(x: Double, y: Double)] = []
        points.reserveCapacity(available)
        for i in 0..<available {
            let x = Double(i) / Double(max(1, available - 1))
            let y = max(-1.0, min(1.0, Double(data[syncIndex + i]) / peak))
            points.append((x, y))
        }
        return points
    }
}

public struct SpectrumBinMapping {
    /// Map an FFT bin index `i` into normalized x coordinate [0, 1] in log-scale (unzoomed) mode.
    public static func logX(binIndex: Int, length: Int) -> Double {
        logX(bin: Double(binIndex), length: length)
    }

    /// Map a fractional FFT bin value into normalized x coordinate [0, 1] in log-scale (unzoomed) mode,
    /// matching upstream `Spectrum.java:272`.
    public static func logX(bin: Double, length: Int) -> Double {
        guard length > 1, bin > 0 else { return 0.0 }
        let lnLen = log(Double(length))
        let val = log(max(1.0, bin)) / lnLen
        return max(0.0, min(1.0, val))
    }

    /// Compute the 2D affine coefficients `(a, d, tx, ty)` that center a Y-up Staff glyph at
    /// `(centerX, centerY)`, flip Y into Y-down canvas space (`a = +scale, d = -scale`, matching
    /// upstream `Staff.java:281-318`), and translate to `(translateX, translateY)`.
    public static func staffGlyphTransform(
        centerX: Double,
        centerY: Double,
        scale: Double,
        translateX: Double,
        translateY: Double
    ) -> (a: Double, d: Double, tx: Double, ty: Double) {
        let s = abs(scale)
        return (
            a: s,
            d: -s,
            tx: translateX - s * centerX,
            ty: translateY + s * centerY
        )
    }

    /// Compute zoomed window bounds [lowerBin, higherBin] around nearest frequency in bin units.
    public static func zoomBounds(lowerHz: Double, higherHz: Double, nearestHz: Double, fps: Double) -> (lowerBin: Double, higherBin: Double, nearestBin: Double) {
        guard fps > 0 else { return (0, 1, 0.5) }
        let l = lowerHz / fps
        let h = higherHz / fps
        let n = nearestHz / fps
        let safeL = min(l, n - 0.25)
        let safeH = max(h, n + 0.25)
        return (safeL, safeH, n)
    }

    /// Normalized x position of a frequency in zoomed mode matching upstream Spectrum.java.
    public static func zoomedX(freqHz: Double, lowerHz: Double, nearestHz: Double) -> Double {
        let lowerBin = lowerHz
        let nearestBin = nearestHz
        let span = nearestBin - lowerBin
        guard abs(span) > 1e-9 else { return 0.5 }
        return (freqHz - lowerHz) / span * 0.5
    }
}

public struct MeterGeometry {
    public static let maxCents: Double = 50.0
    public static let xScaleDivisor: Double = 11.0

    /// Exponential inertia smoothing matching upstream `Meter.update` and `Strobe.update`.
    public static func stepInertia(previous: Double, target: Double, rounds: Double = 20.0) -> Double {
        (previous * (rounds - 1.0) + target) / rounds
    }

    /// Normalized needle position in [-1, 1] relative to +/-50 cents.
    public static func normalizedNeedle(cents: Double) -> Double {
        let clamped = max(-maxCents, min(maxCents, cents))
        return clamped / maxCents
    }
}

public struct SignalMeterGeometry {
    public static let scale = log(0.01)

    /// VU-meter asymmetric smoothing matching upstream `SignalView.update`.
    public static func stepSignal(previous: Double, current: Double) -> Double {
        if previous < current {
            return ((previous * 4.0) + current) / 5.0
        } else {
            return ((previous * 9.0) + current) / 10.0
        }
    }

    /// Compute fractional height [0, 1] for VU signal indicator.
    public static func barFraction(signal: Double) -> Double {
        guard signal > 0.0 else { return 0.0 }
        let v = log(signal) / scale
        return max(0.0, min(1.0, v))
    }
}

public struct StrobeGeometry {
    public static let slowThreshold: Double = 20.0
    public static let mediumThreshold: Double = 30.0
    public static let fastThreshold: Double = 40.0
    public static let scaleValue: Double = 1000.0

    /// Advance strobe offset matching upstream `Strobe.onDraw`.
    public static func advanceOffset(current: Double, cents: Double, width: Double, height: Double) -> Double {
        let size = height / 4.0
        let scale = width / scaleValue
        var offset = current + cents * scale
        if offset > size * 16.0 {
            offset = 0
        } else if offset < 0 {
            offset = size * 16.0
        }
        return offset
    }

    /// Determine blur level (0 = crisp chequers, 1 = mid gradient, 2 = blur gradient, 3 = background solid).
    public static func bandMode(band: Int, cents: Double) -> Int {
        let a = abs(cents)
        switch band {
        case 0:
            if a < slowThreshold { return 0 }
            if a < mediumThreshold { return 1 }
            if a < fastThreshold { return 2 }
            return 3
        case 1:
            return a < mediumThreshold ? 0 : 1
        case 2:
            return a < fastThreshold ? 0 : 1
        default:
            return 0
        }
    }
}
