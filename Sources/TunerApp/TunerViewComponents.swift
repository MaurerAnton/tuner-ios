// SPDX-License-Identifier: GPL-3.0-only
// Native SwiftUI Canvas displays: Scope, Spectrum, Display, Strobe, Staff, Meter, Status, SignalView

import SwiftUI
import Combine
import TunerCore

// MARK: - Shared TunerView Frame

public struct TunerPanelFrame<Content: View>: View {
    let palette: TunerPalette
    let cornerRadius: CGFloat
    let content: () -> Content

    public init(palette: TunerPalette, cornerRadius: CGFloat = 10, @ViewBuilder content: @escaping () -> Content) {
        self.palette = palette
        self.cornerRadius = cornerRadius
        self.content = content
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(Color.black)
            content()
                .clipShape(RoundedRectangle(cornerRadius: max(2, cornerRadius - 3)))
                .padding(3)
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(palette.outline.opacity(0.75), lineWidth: 1.5)
        )
    }
}

// MARK: - Graticule Background

public struct GraticuleView: View {
    let spacing: CGFloat = 14

    public var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.black))
            var grid = Path()
            var x: CGFloat = 0
            while x <= size.width {
                grid.move(to: CGPoint(x: x, y: 0))
                grid.addLine(to: CGPoint(x: x, y: size.height))
                x += spacing
            }
            var y: CGFloat = 0
            while y <= size.height {
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
                y += spacing
            }
            context.stroke(grid, with: .color(Color(red: 0.0, green: 0.50, blue: 0.0).opacity(0.75)), lineWidth: 1.0)
        }
    }
}

// MARK: - Scope Display (Waveform)

public struct ScopeCanvasView: View {
    public let waveform: [Double]
    public let filter: Bool
    public let fundamentalFilter: Bool

    public init(waveform: [Double], filter: Bool, fundamentalFilter: Bool) {
        self.waveform = waveform
        self.filter = filter
        self.fundamentalFilter = fundamentalFilter
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            GraticuleView()
            Canvas { context, size in
                guard size.width > 4, size.height > 4, waveform.count > 2 else { return }
                let midY = size.height / 2
                let shorts = waveform.map { Int16(max(-32767.0, min(32767.0, $0))) }
                let sync = ScopeTraceGeometry.findSyncIndex(data: shorts)
                let pts = ScopeTraceGeometry.normalizedPoints(data: shorts, syncIndex: sync)
                guard pts.count > 1 else { return }

                let maxGen = waveform.reduce(0.0) { max($0, abs($1)) }
                let normPeak = max(4096.0, maxGen)
                let denom = normPeak > 0 ? normPeak : 4096.0

                var path = Path()
                let visibleCount = min(pts.count, 512)
                for i in 0..<visibleCount {
                    let srcIdx = sync + i
                    guard srcIdx < waveform.count else { break }
                    let x = (Double(i) / Double(max(1, visibleCount - 1))) * Double(size.width)
                    let y = midY - (waveform[srcIdx] / denom) * (Double(size.height) * 0.44)
                    let point = CGPoint(x: x, y: y)
                    if i == 0 {
                        path.move(to: point)
                    } else {
                        path.addLine(to: point)
                    }
                }
                context.stroke(path, with: .color(Color.green), lineWidth: 2.0)
            }

            HStack(spacing: 6) {
                if filter {
                    Text("F")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(.yellow)
                        .accessibilityIdentifier("scopeFilterBadge")
                }
                if fundamentalFilter {
                    Text("FF")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(.yellow)
                        .accessibilityIdentifier("scopeFundBadge")
                }
            }
            .padding(.leading, 6)
            .padding(.top, 4)
        }
    }
}

// MARK: - Spectrum Display

public struct SpectrumCanvasView: View {
    public let spectrum: [Double]
    public let snapshot: TunerSnapshot
    public let zoom: Bool
    public let downsample: Bool
    public let useNoteFilters: Bool

    public init(
        spectrum: [Double],
        snapshot: TunerSnapshot,
        zoom: Bool,
        downsample: Bool,
        useNoteFilters: Bool
    ) {
        self.spectrum = spectrum
        self.snapshot = snapshot
        self.zoom = zoom
        self.downsample = downsample
        self.useNoteFilters = useNoteFilters
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            GraticuleView()
            Canvas { context, size in
                guard size.width > 4, size.height > 4, spectrum.count > 2 else { return }

                var maxVal = 0.0
                let activeIndices: [Int]
                var xPositions: [Double] = []

                if zoom, snapshot.nearest > 0, snapshot.fps > 0 {
                    let lower = snapshot.lower / snapshot.fps
                    let higher = snapshot.higher / snapshot.fps
                    let nearest = snapshot.nearest / snapshot.fps
                    let safeLower = min(lower, nearest - 0.35)
                    let safeHigher = max(higher, nearest + 0.35)
                    let span = max(0.25, nearest - safeLower)
                    let lo = max(1, Int(floor(safeLower)))
                    let hi = min(spectrum.count - 1, Int(ceil(safeHigher)))
                    var idxList: [Int] = []
                    if lo <= hi {
                        idxList = Array(lo...hi)
                    } else {
                        idxList = [max(1, min(spectrum.count - 1, Int(nearest)))]
                    }
                    activeIndices = idxList
                    let step = 128
                    var x = 0
                    while x <= step {
                        let targetBin = safeLower + (Double(x) / Double(step)) * (safeHigher - safeLower)
                        let i = max(1, min(spectrum.count - 1, Int(round(targetBin))))
                        let val = spectrum[i]
                        if val > maxVal { maxVal = val }
                        xPositions.append((Double(i) - safeLower) / span * 0.5 * Double(size.width))
                        x += 1
                    }
                } else {
                    let points = 160
                    var idxList: [Int] = []
                    let lnLen = log(Double(spectrum.count))
                    for p in 0...points {
                        let frac = Double(p) / Double(points)
                        let bin = max(1, min(spectrum.count - 1, Int(round(exp(frac * lnLen)))))
                        idxList.append(bin)
                        let val = spectrum[bin]
                        if val > maxVal { maxVal = val }
                        xPositions.append(frac * Double(size.width))
                    }
                    activeIndices = idxList
                }

                let scaleMax = max(1.0, maxVal)
                let yScale = Double(size.height) * 0.92 / scaleMax

                // Fill and stroke trace
                var linePath = Path()
                var fillPath = Path()
                fillPath.move(to: CGPoint(x: 0, y: size.height))
                for (n, bin) in activeIndices.enumerated() {
                    guard bin >= 1 && bin < spectrum.count, n < xPositions.count else { continue }
                    let x = CGFloat(xPositions[n])
                    let y = CGFloat(Double(size.height) - spectrum[bin] * yScale)
                    if n == 0 {
                        linePath.move(to: CGPoint(x: x, y: y))
                        fillPath.addLine(to: CGPoint(x: x, y: size.height))
                    } else {
                        linePath.addLine(to: CGPoint(x: x, y: y))
                    }
                    fillPath.addLine(to: CGPoint(x: x, y: y))
                }
                fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
                fillPath.closeSubpath()

                context.fill(fillPath, with: .color(Color.green.opacity(0.25)))
                context.stroke(linePath, with: .color(Color.green), lineWidth: 2.0)

                // Center line in zoom mode
                if zoom {
                    var center = Path()
                    center.move(to: CGPoint(x: size.width / 2, y: 0))
                    center.addLine(to: CGPoint(x: size.width / 2, y: size.height))
                    context.stroke(center, with: .color(Color.green.opacity(0.5)), lineWidth: 1.0)
                }

                // Yellow markers and cents labels for maxima (matching Spectrum.java:189-192, 272, 287-290)
                var markerPath = Path()
                var centsLabels: [(CGFloat, String)] = []
                for entry in snapshot.maxima {
                    let freq = entry.frequency
                    guard freq > 0, snapshot.fps > 0 else { continue }
                    let xNorm: Double
                    if zoom, snapshot.nearest > 0 {
                        let lower = min(snapshot.lower / snapshot.fps, snapshot.nearest / snapshot.fps - 0.35)
                        let nearest = snapshot.nearest / snapshot.fps
                        let span = max(0.25, nearest - lower)
                        xNorm = (freq / snapshot.fps - lower) / span * 0.5
                    } else {
                        xNorm = SpectrumBinMapping.logX(bin: freq / snapshot.fps, length: spectrum.count)
                    }
                    guard xNorm >= 0 && xNorm <= 1 else { continue }
                    let x = CGFloat(xNorm) * size.width
                    markerPath.move(to: CGPoint(x: x, y: 0))
                    markerPath.addLine(to: CGPoint(x: x, y: size.height))
                    if entry.reference > 0 {
                        let c = -12.0 * log2(entry.reference / freq)
                        if !c.isNaN && !c.isInfinite {
                            centsLabels.append((x, String(format: "%+1.0f", c * 100.0)))
                        }
                    }
                }
                context.stroke(markerPath, with: .color(.yellow), lineWidth: 1.5)
                for (x, labelText) in centsLabels {
                    let resolved = context.resolve(
                        Text(labelText)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(.yellow)
                    )
                    let clampedX = min(max(x, 14), max(14, size.width - 14))
                    context.draw(resolved, at: CGPoint(x: clampedX, y: max(10, size.height - 10)), anchor: .center)
                }
            }

            HStack(spacing: 6) {
                if downsample {
                    Text("D")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(.yellow)
                        .accessibilityIdentifier("spectrumDownBadge")
                }
                if useNoteFilters {
                    Text("NF")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(.yellow)
                        .accessibilityIdentifier("spectrumNoteFilterBadge")
                }
            }
            .padding(.leading, 6)
            .padding(.top, 4)
        }
    }
}

// MARK: - Main Note Display

public struct TunerDisplayView: View {
    public let snapshot: TunerSnapshot
    public let prefs: TunerPreferences
    public let palette: TunerPalette

    public init(snapshot: TunerSnapshot, prefs: TunerPreferences, palette: TunerPalette) {
        self.snapshot = snapshot
        self.prefs = prefs
        self.palette = palette
    }

    private let octaveUnit = 12
    private let notes = ["C", "C", "D", "E", "E", "F", "F", "G", "A", "A", "B", "B"]
    private let bachs = ["C", "C", "D", "E", "E", "F", "F", "G", "A", "A", "B", "H"]
    private let solfa = ["Do", "Do", "Re", "Mi", "Mi", "Fa", "Fa", "Sol", "La", "La", "Si", "Si"]
    private let sharps = ["", "\u{266F}", "", "\u{266D}", "", "", "\u{266F}", "", "\u{266D}", "", "\u{266D}", ""]
    private let flats = ["", "\u{266F}", "", "\u{266D}", "", "", "\u{266F}", "", "\u{266D}", "", "", ""]

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                palette.panelBackground

                if prefs.multipleNotes {
                    multipleView(size: geo.size)
                } else {
                    singleView(size: geo.size)
                }

                if prefs.lockDisplay {
                    Image(systemName: "lock.fill")
                        .font(.system(size: max(14, geo.size.height * 0.12)))
                        .foregroundColor(palette.lockBitmapTint)
                        .padding(8)
                        .accessibilityIdentifier("displayLockIcon")
                }
            }
        }
    }

    private func singleView(size: CGSize) -> some View {
        let pad = max(8.0, size.width / 32.0)
        let noteIdx = ((snapshot.note - prefs.transpose + octaveUnit) % octaveUnit + octaveUnit) % octaveUnit
        let oct = (snapshot.note - prefs.transpose) / octaveUnit
        let primary = prefs.solfa ? solfa[noteIdx] : (prefs.bach ? bachs[noteIdx] : notes[noteIdx])
        let accidental = prefs.bach ? flats[noteIdx] : sharps[noteIdx]
        let largerSize = max(28.0, size.height * 0.46)
        let largeSize = max(20.0, size.height * 0.30)
        let mediumSize = max(14.0, size.height * 0.19)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                HStack(alignment: .top, spacing: 2) {
                    Text(primary)
                        .font(.system(size: largerSize, weight: .bold, design: .rounded))
                        .foregroundColor(palette.textPrimary)
                        .accessibilityIdentifier("displayMainNote")
                    VStack(alignment: .leading, spacing: -2) {
                        Text(accidental)
                            .font(.system(size: largerSize * 0.50, weight: .bold))
                            .foregroundColor(palette.textPrimary)
                        Text("\(oct)")
                            .font(.system(size: largerSize * 0.46, weight: .semibold))
                            .foregroundColor(palette.textPrimary)
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 4)
                Text(String(format: "%+5.2f\u{00A2}", snapshot.cents))
                    .font(.system(size: largeSize, weight: .semibold, design: .monospaced))
                    .foregroundColor(abs(snapshot.cents) < 5.0 && snapshot.frequency > 0 ? Color.green : palette.textPrimary)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .accessibilityIdentifier("displayCents")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 2)

            HStack {
                Text(String(format: "%4.2fHz", snapshot.nearest))
                    .font(.system(size: mediumSize, weight: .medium, design: .monospaced))
                    .foregroundColor(palette.textPrimary)
                    .accessibilityIdentifier("displayNearestHz")
                Spacer()
                Text(String(format: "%4.2fHz", snapshot.frequency))
                    .font(.system(size: mediumSize, weight: .medium, design: .monospaced))
                    .foregroundColor(palette.textPrimary)
                    .accessibilityIdentifier("displayFrequencyHz")
            }

            HStack {
                Text(String(format: "%4.2fHz", prefs.referenceFrequency))
                    .font(.system(size: mediumSize * 0.85, weight: .regular, design: .monospaced))
                    .foregroundColor(palette.textSecondary)
                Spacer()
                Text(String(format: "%+5.2fHz", snapshot.difference))
                    .font(.system(size: mediumSize * 0.85, weight: .regular, design: .monospaced))
                    .foregroundColor(palette.textSecondary)
                    .accessibilityIdentifier("displayDifferenceHz")
            }
        }
        .padding(.horizontal, pad)
        .padding(.vertical, max(6, pad * 0.6))
    }

    private func multipleView(size: CGSize) -> some View {
        let pad = max(6.0, size.width / 32.0)
        let rowSize = max(10.0, min(size.height / 6.5, size.width / 22.0))
        let rows: [MaximaEntry] = snapshot.count > 0
            ? snapshot.maxima
            : [MaximaEntry(frequency: snapshot.frequency, reference: snapshot.nearest, note: snapshot.note)]

        return ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, item in
                    let noteIdx = ((item.note - prefs.transpose + octaveUnit) % octaveUnit + octaveUnit) % octaveUnit
                    let oct = (item.note - prefs.transpose) / octaveUnit
                    let c = item.frequency > 0 ? -12.0 * log2(item.reference / item.frequency) * 100.0 : 0.0
                    let centsVal = c.isNaN ? 0.0 : c
                    HStack(spacing: 6) {
                        Text("\(notes[noteIdx])\(sharps[noteIdx])\(oct)")
                            .font(.system(size: rowSize, weight: .bold, design: .monospaced))
                            .foregroundColor(palette.textPrimary)
                            .frame(width: rowSize * 4.2, alignment: .leading)
                        Text(String(format: "%+5.2f\u{00A2}", centsVal))
                            .font(.system(size: rowSize, weight: .medium, design: .monospaced))
                            .foregroundColor(palette.textPrimary)
                            .frame(width: rowSize * 5.4, alignment: .leading)
                        Text(String(format: "%4.2fHz", item.reference))
                            .font(.system(size: rowSize, weight: .medium, design: .monospaced))
                            .foregroundColor(palette.textPrimary)
                            .frame(width: rowSize * 5.4, alignment: .leading)
                        Text(String(format: "%4.2fHz", item.frequency))
                            .font(.system(size: rowSize, weight: .medium, design: .monospaced))
                            .foregroundColor(palette.textPrimary)
                            .frame(width: rowSize * 5.4, alignment: .leading)
                        Spacer(minLength: 2)
                        Text(String(format: "%+5.2fHz", item.reference - item.frequency))
                            .font(.system(size: rowSize, weight: .medium, design: .monospaced))
                            .foregroundColor(palette.textSecondary)
                    }
                }
            }
            .padding(.horizontal, pad)
            .padding(.vertical, 8)
        }
    }
}

// MARK: - Strobe Display

public struct StrobeCanvasView: View {
    public let cents: Double
    public let preset: Int
    public let customForeground: UInt32
    public let customBackground: UInt32
    public let palette: TunerPalette

    @State private var smoothedCents: Double = 0.0
    @State private var offset: CGFloat = 0.0

    public init(
        cents: Double,
        preset: Int,
        customForeground: UInt32,
        customBackground: UInt32,
        palette: TunerPalette
    ) {
        self.cents = cents
        self.preset = preset
        self.customForeground = customForeground
        self.customBackground = customBackground
        self.palette = palette
    }

    private let timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()

    public var body: some View {
        GeometryReader { geo in
            let colors = StrobeColourResolver.resolve(
                preset: preset,
                customForeground: customForeground,
                customBackground: customBackground
            )
            Canvas { context, size in
                let bandH = size.height / 4.0
                let baseBlock = size.height / 4.0
                let multipliers = [1.0, 2.0, 4.0, 8.0]

                for band in 0..<4 {
                    let y0 = CGFloat(band) * bandH
                    let rect = CGRect(x: 0, y: y0, width: size.width, height: bandH)
                    let mode = StrobeGeometry.bandMode(band: band, cents: smoothedCents)
                    let blockW = max(8.0, baseBlock * CGFloat(multipliers[band]))

                    context.drawLayer { layer in
                        layer.clip(to: Path(rect))
                        if mode == 3 {
                            layer.fill(Path(rect), with: .color(colors.background))
                        } else if mode == 2 {
                            // Blurred gradient between background and intermediate colour
                            let shifted = offset.truncatingRemainder(dividingBy: blockW * 2.0)
                            let grad = Gradient(colors: [colors.background, colors.mid, colors.background])
                            let startX = rect.minX - blockW * 2 + shifted
                            layer.fill(
                                Path(rect),
                                with: .linearGradient(
                                    grad,
                                    startPoint: CGPoint(x: startX, y: y0),
                                    endPoint: CGPoint(x: startX + blockW * 2, y: y0)
                                )
                            )
                        } else {
                            // Crisp chequers (mode 0) or soft mid gradient (mode 1)
                            let shifted = offset.truncatingRemainder(dividingBy: blockW * 2.0)
                            var x = rect.minX - blockW * 2 + shifted
                            var flip = false
                            while x < rect.maxX + blockW * 2 {
                                let col = flip ? colors.background : colors.foreground
                                let r = CGRect(x: x, y: y0, width: blockW, height: bandH)
                                layer.fill(Path(r), with: .color(mode == 1 ? colors.mid : col))
                                x += blockW
                                flip.toggle()
                            }
                        }
                    }
                }
            }
            .onReceive(timer) { _ in
                smoothedCents = MeterGeometry.stepInertia(previous: smoothedCents, target: cents, rounds: 20.0)
                let newOffset = StrobeGeometry.advanceOffset(
                    current: Double(offset),
                    cents: smoothedCents,
                    width: Double(geo.size.width),
                    height: Double(geo.size.height)
                )
                offset = CGFloat(newOffset)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Staff Display (Vector Bezier paths ported verbatim from Staff.java)

public struct StaffCanvasView: View {
    public let snapshot: TunerSnapshot
    public let transpose: Int
    public let palette: TunerPalette

    // Treble clef Bezier coordinates (exact port from Staff.java tc[])
    private static let tc: [(CGFloat, CGFloat)] = [
        (-6, 16), (-8, 13),
        (-14, 19), (-10, 35), (2, 35),
        (8, 37), (21, 30), (21, 17),
        (21, 5), (10, -1), (0, -1),
        (-12, -1), (-23, 5), (-23, 22),
        (-23, 29), (-22, 37), (-7, 49),
        (10, 61), (10, 68), (10, 73),
        (10, 78), (9, 82), (7, 82),
        (2, 78), (-2, 68), (-2, 62),
        (-2, 25), (10, 18), (11, -8),
        (11, -18), (5, -23), (-4, -23),
        (-10, -23), (-15, -18), (-15, -13),
        (-15, -8), (-12, -4), (-7, -4),
        (3, -4), (3, -20), (-6, -17),
        (-5, -23), (9, -20), (9, -9),
        (7, 24), (-5, 30), (-5, 67),
        (-5, 78), (-2, 87), (7, 91),
        (13, 87), (18, 80), (17, 73),
        (17, 62), (10, 54), (1, 45),
        (-5, 38), (-15, 33), (-15, 19),
        (-15, 7), (-8, 1), (0, 1),
        (8, 1), (15, 6), (15, 14),
        (15, 23), (7, 26), (2, 26),
        (-5, 26), (-9, 21), (-6, 16)
    ]

    // Bass clef Bezier coordinates (exact port from Staff.java bc[])
    private static let bc: [(CGFloat, CGFloat)] = [
        (-2.3, 3),
        (6, 7), (10.5, 12), (10.5, 16),
        (10.5, 20.5), (8.5, 23.5), (6.2, 23.3),
        (5.2, 23.5), (2, 23.5), (0.5, 19.5),
        (2, 20), (4, 19.5), (4, 18),
        (4, 17), (3.5, 16), (2, 16),
        (1, 16), (0, 16.9), (0, 18.5),
        (0, 21), (2.1, 24), (6, 24),
        (10, 24), (13.5, 21.5), (13.5, 16.5),
        (13.5, 11), (7, 5.5), (-2.0, 2.8),
        (14.9, 21),
        (14.9, 22.5), (16.9, 22.5), (16.9, 21),
        (16.9, 19.5), (14.9, 19.5), (14.9, 21),
        (14.9, 15),
        (14.9, 16.5), (16.9, 16.5), (16.9, 15),
        (16.9, 13.5), (14.9, 13.5), (14.9, 15)
    ]

    // Note head Bezier coordinates (exact port from Staff.java hd[])
    private static let hd: [(CGFloat, CGFloat)] = [
        (8, 0),
        (8, 8), (-8, 8), (-8, 0),
        (-8, -8), (8, -8), (8, 0)
    ]

    // Sharp symbol polygon (exact port from Staff.java sp[])
    private static let sp: [(CGFloat, CGFloat)] = [
        (35, 35), (8, 22), (8, 46), (35, 59), (35, 101), (8, 88), (8, 111), (35, 125),
        (35, 160), (44, 160), (44, 129), (80, 147), (80, 183), (89, 183), (89, 151),
        (116, 165), (116, 141), (89, 127), (89, 86), (116, 100), (116, 75), (89, 62),
        (89, 19), (80, 19), (80, 57), (44, 39), (44, -1), (35, -1), (35, 35),
        (44, 64), (80, 81), (80, 123), (44, 105), (44, 64)
    ]

    // Flat symbol Bezier coordinates (exact port from Staff.java ft[])
    private static let ft: [(CGFloat, CGFloat)] = [
        (20, 86),
        (28, 102.667), (41.6667, 111), (61, 111),
        (71.6667, 111), (80.3333, 107.5), (87, 100.5),
        (93.6667, 93.5), (97, 83.6667), (97, 71),
        (97, 53), (89, 36.6667), (73, 22),
        (57, 7.33333), (35.3333, -1.33333), (8, -4),
        (8, 195), (20, 195), (20, 86), (20, 7),
        (35.3333, 9), (47.8333, 15.6667), (57.5, 27),
        (67.1667, 38.3333), (72, 51.6667), (72, 67),
        (72, 75.6667), (70.1667, 82.3333), (66.5, 87),
        (62.8333, 91.6667), (57.3333, 94), (50, 94),
        (41.3333, 94), (34.1667, 90.3333), (28.5, 83),
        (22.8333, 75.6667), (20, 64.6667), (20, 50),
        (20, 7)
    ]

    public init(snapshot: TunerSnapshot, transpose: Int, palette: TunerPalette) {
        self.snapshot = snapshot
        self.transpose = transpose
        self.palette = palette
    }

    public var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.panelBackground))
            let height = size.height
            let width = size.width
            let lineHeight = height / 14.0
            let lineWidth = width / 16.0
            let margin = width / 32.0
            let color = palette.textPrimary

            // Translate to center vertically (matching canvas.translate(0, height / 2f))
            let midY = height / 2.0

            // Draw staff lines (5 above, 5 below grand staff)
            var staffPath = Path()
            for i in 1...5 {
                let delta = CGFloat(i) * lineHeight
                staffPath.move(to: CGPoint(x: margin, y: midY + delta))
                staffPath.addLine(to: CGPoint(x: width - margin, y: midY + delta))
                staffPath.move(to: CGPoint(x: margin, y: midY - delta))
                staffPath.addLine(to: CGPoint(x: width - margin, y: midY - delta))
            }

            // Ledger lines
            staffPath.move(to: CGPoint(x: width / 2 - lineWidth * 0.5, y: midY))
            staffPath.addLine(to: CGPoint(x: width / 2 + lineWidth * 0.5, y: midY))
            staffPath.move(to: CGPoint(x: width / 2 + lineWidth * 5.5, y: midY - lineHeight * 6))
            staffPath.addLine(to: CGPoint(x: width / 2 + lineWidth * 6.5, y: midY - lineHeight * 6))
            staffPath.move(to: CGPoint(x: width / 2 - lineWidth * 5.5, y: midY + lineHeight * 6))
            staffPath.addLine(to: CGPoint(x: width / 2 - lineWidth * 6.5, y: midY + lineHeight * 6))

            context.stroke(staffPath, with: .color(color.opacity(0.85)), lineWidth: 1.5)

            // Build & transform Treble Clef
            let tclef = Self.buildTrebleClef(height: height, lineHeight: lineHeight, lineWidth: lineWidth, margin: margin)
            context.fill(tclef, with: .color(color))
            context.stroke(tclef, with: .color(color), lineWidth: 1.2)

            // Build & transform Bass Clef
            let bclef = Self.buildBassClef(lineHeight: lineHeight, lineWidth: lineWidth, margin: margin)
            context.fill(bclef, with: .color(color))
            context.stroke(bclef, with: .color(color), lineWidth: 1.2)

            // Determine note position (same wrap logic as StaffNoteLayout)
            let layout = StaffNoteLayout.compute(noteNumber: snapshot.note, transpose: transpose)
            let xBase = lineWidth * 14.0
            let yBase = lineHeight * 14.0
            let dx = CGFloat(layout.dxInLineWidths) * lineWidth
            let dy = CGFloat(layout.dyInLineHeights) * lineHeight
            let noteCenter = CGPoint(
                x: (width / 2.0) - xBase + dx,
                y: midY + yBase - dy
            )

            // Draw note head
            let hnote = Self.buildNoteHead(lineHeight: lineHeight)
            let headTransform = CGAffineTransform(translationX: noteCenter.x, y: noteCenter.y)
            let transformedHead = hnote.applying(headTransform)
            context.fill(transformedHead, with: .color(color))
            context.stroke(transformedHead, with: .color(color), lineWidth: 1.5)

            // Draw accidental
            switch layout.accidentalKind {
            case StaffNoteLayout.sharp:
                let sharp = Self.buildSharp(lineHeight: lineHeight, lineWidth: lineWidth)
                let tSharp = sharp.applying(CGAffineTransform(translationX: noteCenter.x, y: noteCenter.y))
                context.fill(tSharp, with: .color(color))
                context.stroke(tSharp, with: .color(color), lineWidth: 1.0)
            case StaffNoteLayout.flat:
                let flat = Self.buildFlat(lineHeight: lineHeight, lineWidth: lineWidth)
                let tFlat = flat.applying(CGAffineTransform(translationX: noteCenter.x, y: noteCenter.y))
                context.fill(tFlat, with: .color(color))
                context.stroke(tFlat, with: .color(color), lineWidth: 1.0)
            default:
                break
            }
        }
        .accessibilityIdentifier("staffCanvas")
    }

    // MARK: - Vector Path Builders (matching Staff.java size-change math)

    private static func boundsOf(_ path: Path) -> CGRect {
        path.boundingRect
    }

    private static func buildTrebleClef(height: CGFloat, lineHeight: CGFloat, lineWidth: CGFloat, margin: CGFloat) -> Path {
        var raw = Path()
        raw.move(to: CGPoint(x: tc[0].0, y: tc[0].1))
        raw.addLine(to: CGPoint(x: tc[1].0, y: tc[1].1))
        var i = 2
        while i + 2 < tc.count {
            raw.addCurve(
                to: CGPoint(x: tc[i + 2].0, y: tc[i + 2].1),
                control1: CGPoint(x: tc[i].0, y: tc[i].1),
                control2: CGPoint(x: tc[i + 1].0, y: tc[i + 1].1)
            )
            i += 3
        }
        let b = boundsOf(raw)
        let centerX = (b.minX + b.maxX) / 2.0
        let centerY = (b.minY + b.maxY) / 2.0
        let heightSpan = max(1.0, b.maxY - b.minY)
        let scale = (height / 2.0) / heightSpan

        let m = SpectrumBinMapping.staffGlyphTransform(
            centerX: Double(centerX),
            centerY: Double(centerY),
            scale: Double(scale),
            translateX: Double(margin + lineWidth / 2.0),
            translateY: Double(-lineHeight * 3.0)
        )
        let t = CGAffineTransform(a: m.a, b: 0, c: 0, d: m.d, tx: m.tx, ty: m.ty)
        return raw.applying(t)
    }

    private static func buildBassClef(lineHeight: CGFloat, lineWidth: CGFloat, margin: CGFloat) -> Path {
        var raw = Path()
        raw.move(to: CGPoint(x: bc[0].0, y: bc[0].1))
        var i = 1
        while i < 28 && i + 2 < bc.count {
            raw.addCurve(
                to: CGPoint(x: bc[i + 2].0, y: bc[i + 2].1),
                control1: CGPoint(x: bc[i].0, y: bc[i].1),
                control2: CGPoint(x: bc[i + 1].0, y: bc[i + 1].1)
            )
            i += 3
        }
        raw.move(to: CGPoint(x: bc[28].0, y: bc[28].1))
        i = 29
        while i < 35 && i + 2 < bc.count {
            raw.addCurve(
                to: CGPoint(x: bc[i + 2].0, y: bc[i + 2].1),
                control1: CGPoint(x: bc[i].0, y: bc[i].1),
                control2: CGPoint(x: bc[i + 1].0, y: bc[i + 1].1)
            )
            i += 3
        }
        raw.move(to: CGPoint(x: bc[35].0, y: bc[35].1))
        i = 36
        while i + 2 < bc.count {
            raw.addCurve(
                to: CGPoint(x: bc[i + 2].0, y: bc[i + 2].1),
                control1: CGPoint(x: bc[i].0, y: bc[i].1),
                control2: CGPoint(x: bc[i + 1].0, y: bc[i + 1].1)
            )
            i += 3
        }
        let b = boundsOf(raw)
        let centerX = (b.minX + b.maxX) / 2.0
        let centerY = (b.minY + b.maxY) / 2.0
        let heightSpan = max(1.0, b.maxY - b.minY)
        let scale = (lineHeight * 4.0) / heightSpan

        let m = SpectrumBinMapping.staffGlyphTransform(
            centerX: Double(centerX),
            centerY: Double(centerY),
            scale: Double(scale),
            translateX: Double(margin + lineWidth / 2.0),
            translateY: Double(lineHeight * 3.0)
        )
        let t = CGAffineTransform(a: m.a, b: 0, c: 0, d: m.d, tx: m.tx, ty: m.ty)
        return raw.applying(t)
    }

    private static func buildNoteHead(lineHeight: CGFloat) -> Path {
        var raw = Path()
        raw.move(to: CGPoint(x: hd[0].0, y: hd[0].1))
        var i = 1
        while i + 2 < hd.count {
            raw.addCurve(
                to: CGPoint(x: hd[i + 2].0, y: hd[i + 2].1),
                control1: CGPoint(x: hd[i].0, y: hd[i].1),
                control2: CGPoint(x: hd[i + 1].0, y: hd[i + 1].1)
            )
            i += 3
        }
        let b = boundsOf(raw)
        let heightSpan = max(1.0, b.maxY - b.minY)
        let scale = (lineHeight * 1.5) / heightSpan
        return raw.applying(CGAffineTransform(scaleX: scale, y: -scale))
    }

    private static func buildSharp(lineHeight: CGFloat, lineWidth: CGFloat) -> Path {
        var raw = Path()
        raw.move(to: CGPoint(x: sp[0].0, y: sp[0].1))
        for i in 1..<28 {
            raw.addLine(to: CGPoint(x: sp[i].0, y: sp[i].1))
        }
        raw.move(to: CGPoint(x: sp[28].0, y: sp[28].1))
        for i in 29..<sp.count {
            raw.addLine(to: CGPoint(x: sp[i].0, y: sp[i].1))
        }
        let b = boundsOf(raw)
        let centerX = (b.minX + b.maxX) / 2.0
        let centerY = (b.minY + b.maxY) / 2.0
        let heightSpan = max(1.0, b.maxY - b.minY)
        let scale = (lineHeight * 3.0) / heightSpan

        let m = SpectrumBinMapping.staffGlyphTransform(
            centerX: Double(centerX),
            centerY: Double(centerY),
            scale: Double(scale),
            translateX: Double(-lineWidth / 2.0),
            translateY: 0.0
        )
        let t = CGAffineTransform(a: m.a, b: 0, c: 0, d: m.d, tx: m.tx, ty: m.ty)
        return raw.applying(t)
    }

    private static func buildFlat(lineHeight: CGFloat, lineWidth: CGFloat) -> Path {
        var raw = Path()
        raw.move(to: CGPoint(x: ft[0].0, y: ft[0].1))
        var i = 1
        while i < 15 {
            raw.addCurve(
                to: CGPoint(x: ft[i + 2].0, y: ft[i + 2].1),
                control1: CGPoint(x: ft[i].0, y: ft[i].1),
                control2: CGPoint(x: ft[i + 1].0, y: ft[i + 1].1)
            )
            i += 3
        }
        for k in 15..<19 {
            raw.addLine(to: CGPoint(x: ft[k].0, y: ft[k].1))
        }
        raw.move(to: CGPoint(x: ft[19].0, y: ft[19].1))
        i = 20
        while i < 37 {
            raw.addCurve(
                to: CGPoint(x: ft[i + 2].0, y: ft[i + 2].1),
                control1: CGPoint(x: ft[i].0, y: ft[i].1),
                control2: CGPoint(x: ft[i + 1].0, y: ft[i + 1].1)
            )
            i += 3
        }
        raw.addLine(to: CGPoint(x: ft[38].0, y: ft[38].1))

        let b = boundsOf(raw)
        let centerX = (b.minX + b.maxX) / 2.0
        let centerY = (b.minY + b.maxY) / 2.0
        let heightSpan = max(1.0, b.maxY - b.minY)
        let scale = (lineHeight * 3.0) / heightSpan

        let m = SpectrumBinMapping.staffGlyphTransform(
            centerX: Double(centerX),
            centerY: Double(centerY),
            scale: Double(scale),
            translateX: Double(-lineWidth / 2.0),
            translateY: Double(-lineHeight / 2.0)
        )
        let t = CGAffineTransform(a: m.a, b: 0, c: 0, d: m.d, tx: m.tx, ty: m.ty)
        return raw.applying(t)
    }
}

// MARK: - Analog Cents Meter

public struct MeterCanvasView: View {
    public let cents: Double
    public let keepScreenOn: Bool
    public let palette: TunerPalette

    @State private var smoothedCents: Double = 0.0
    private let timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()

    public init(cents: Double, keepScreenOn: Bool, palette: TunerPalette) {
        self.cents = cents
        self.keepScreenOn = keepScreenOn
        self.palette = palette
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                palette.panelBackground

                Canvas { context, size in
                    let width = size.width
                    let height = size.height
                    let medium = max(12.0, height / 3.0)
                    let xScale = width / CGFloat(MeterGeometry.xScaleDivisor)

                    // Legend labels 50, 40, 30, 20, 10, 0
                    let legendY = medium * 0.85
                    let centreX = width / 2.0
                    for i in 0...5 {
                        let label = "\(i * 10)"
                        let dx = CGFloat(i) * xScale
                        let text = Text(label)
                            .font(.system(size: medium * 0.75, weight: .medium, design: .monospaced))
                            .foregroundColor(palette.textPrimary)
                        context.draw(text, at: CGPoint(x: centreX + dx, y: legendY), anchor: .center)
                        if i != 0 {
                            context.draw(text, at: CGPoint(x: centreX - dx, y: legendY), anchor: .center)
                        }
                    }

                    // Scale ticks
                    let scaleTopY = legendY + medium * 0.55
                    let scaleBottomY = scaleTopY + medium * 0.5
                    var ticks = Path()
                    for i in 0...5 {
                        let dx = CGFloat(i) * xScale
                        ticks.move(to: CGPoint(x: centreX + dx, y: scaleTopY))
                        ticks.addLine(to: CGPoint(x: centreX + dx, y: scaleBottomY))
                        if i != 0 {
                            ticks.move(to: CGPoint(x: centreX - dx, y: scaleTopY))
                            ticks.addLine(to: CGPoint(x: centreX - dx, y: scaleBottomY))
                        }
                    }
                    for i in 0...25 {
                        if i % 5 == 0 { continue }
                        let dx = CGFloat(i) * xScale / 5.0
                        ticks.move(to: CGPoint(x: centreX + dx, y: scaleTopY))
                        ticks.addLine(to: CGPoint(x: centreX + dx, y: scaleBottomY - medium * 0.18))
                        if i != 0 {
                            ticks.move(to: CGPoint(x: centreX - dx, y: scaleTopY))
                            ticks.addLine(to: CGPoint(x: centreX - dx, y: scaleBottomY - medium * 0.18))
                        }
                    }
                    context.stroke(ticks, with: .color(palette.textPrimary.opacity(0.8)), lineWidth: 2.0)

                    // Horizontal bar outline
                    let barTop = scaleBottomY + medium * 0.65
                    let barBottom = barTop + max(8.0, height * 0.10)
                    let barLeft = width / 36.0
                    let barRight = width - width / 36.0
                    let barRect = CGRect(x: barLeft, y: barTop, width: barRight - barLeft, height: barBottom - barTop)
                    context.stroke(Path(barRect), with: .color(palette.outline), lineWidth: 1.5)

                    // Center zero marker
                    var centerLine = Path()
                    centerLine.move(to: CGPoint(x: centreX, y: barTop - 4))
                    centerLine.addLine(to: CGPoint(x: centreX, y: barBottom + 4))
                    context.stroke(centerLine, with: .color(Color.green.opacity(0.75)), lineWidth: 2.0)

                    // Thumb position
                    let normalized = CGFloat(MeterGeometry.normalizedNeedle(cents: smoothedCents))
                    let thumbX = centreX + normalized * (width / 2.0 - width / 24.0)
                    let thumbW = max(14.0, height * 0.16)
                    let thumbH = max(16.0, (barBottom - barTop) * 1.45)
                    let thumbRect = CGRect(x: thumbX - thumbW / 2.0, y: barTop - (thumbH - (barBottom - barTop)) / 2.0, width: thumbW, height: thumbH)
                    let thumbPath = Path(roundedRect: thumbRect, cornerRadius: 6)
                    context.fill(thumbPath, with: .color(abs(smoothedCents) < 3.0 ? Color.green : palette.accentYellow))
                    context.stroke(thumbPath, with: .color(palette.outline), lineWidth: 1.8)
                }
                .onReceive(timer) { _ in
                    smoothedCents = MeterGeometry.stepInertia(previous: smoothedCents, target: cents, rounds: 20.0)
                }

                if keepScreenOn {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(palette.textSecondary)
                        .padding(6)
                        .accessibilityIdentifier("meterScreenOnIcon")
                }
            }
        }
    }
}

// MARK: - Status Bar

public struct StatusBarView: View {
    public let snapshot: TunerSnapshot
    public let prefs: TunerPreferences
    public let palette: TunerPalette

    public init(snapshot: TunerSnapshot, prefs: TunerPreferences, palette: TunerPalette) {
        self.snapshot = snapshot
        self.prefs = prefs
        self.palette = palette
    }

    public var body: some View {
        var parts: [String] = ["Sample rate: \(snapshot.sampleRate)"]
        if prefs.transpose != 0 {
            parts.append("Transpose: \(TransposeOption.label(for: prefs.transpose))")
        }
        if prefs.filter { parts.append("filter") }
        if prefs.fundamentalFilter { parts.append("fund") }
        if prefs.useNoteFilters { parts.append("note") }
        if prefs.downsample { parts.append("down") }
        if prefs.zoom { parts.append("zoom") }
        if prefs.lockDisplay { parts.append("lock") }
        if prefs.multipleNotes { parts.append("mult") }
        if prefs.keepScreenOn { parts.append("screen") }
        if prefs.strobeEnabled { parts.append("strobe") }

        let summary = parts.joined(separator: "  ")

        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(palette.outline.opacity(0.6), lineWidth: 1.5)
                .background(RoundedRectangle(cornerRadius: 10).fill(palette.panelBackground))

            ScrollView(.horizontal, showsIndicators: false) {
                Text(summary)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundColor(palette.textPrimary)
                    .padding(.horizontal, 10)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityIdentifier("statusBarText")
            }
        }
        .frame(height: 32)
    }
}

// MARK: - Toolbar Signal Level Meter (SignalView.java)

public struct SignalBarView: View {
    public let signalLevel: Float

    @State private var smoothed: Double = 0.0
    private let timer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    public init(signalLevel: Float) {
        self.signalLevel = signalLevel
    }

    public var body: some View {
        Canvas { context, size in
            let frac = CGFloat(SignalMeterGeometry.barFraction(signal: smoothed))
            let barHeight = size.height * 0.78
            let barWidth = size.width * 0.5
            let originX = (size.width - barWidth) / 2.0
            let originY = (size.height - barHeight) / 2.0

            let backgroundRect = CGRect(x: originX, y: originY, width: barWidth, height: barHeight)
            context.fill(Path(roundedRect: backgroundRect, cornerRadius: 3), with: .color(Color.white.opacity(0.18)))

            let filledHeight = barHeight * frac
            let filledRect = CGRect(x: originX, y: originY + (barHeight - filledHeight), width: barWidth, height: filledHeight)
            context.drawLayer { layer in
                layer.clip(to: Path(roundedRect: filledRect, cornerRadius: 3))
                let fullRect = CGRect(x: originX, y: originY, width: barWidth, height: barHeight)
                layer.fill(
                    Path(fullRect),
                    with: .linearGradient(
                        Gradient(colors: [.green, .yellow, .red]),
                        startPoint: CGPoint(x: originX, y: originY),
                        endPoint: CGPoint(x: originX, y: originY + barHeight)
                    )
                )
            }
        }
        .frame(width: 22, height: 28)
        .onReceive(timer) { _ in
            smoothed = SignalMeterGeometry.stepSignal(previous: smoothed, current: Double(signalLevel))
        }
        .accessibilityIdentifier("signalBar")
    }
}
