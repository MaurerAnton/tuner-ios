// SPDX-License-Identifier: GPL-3.0-only
// HSV colour wheel picker and live Strobe preview (ported from ColourPicker.java, ColourPickerPreference.java, StrobeView.java)

import SwiftUI
import TunerCore

public struct HSVColourWheel: View {
    @Binding public var selectedColour: RGBAColour
    public var label: String

    @State private var hue: Double = 0.0
    @State private var saturation: Double = 1.0
    @State private var brightness: Double = 1.0

    public init(colour: Binding<RGBAColour>, label: String) {
        self._selectedColour = colour
        self.label = label
        if let rgb = Self.rgbToHSV(colour.wrappedValue) {
            self._hue = State(initialValue: rgb.h)
            self._saturation = State(initialValue: rgb.s)
            self._brightness = State(initialValue: rgb.v)
        }
    }

    public var body: some View {
        VStack(spacing: 8) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)

            GeometryReader { geo in
                let diameter = min(geo.size.width, geo.size.height)
                let outerRadius = diameter / 2.0
                let strokeWidth = diameter / 5.0
                let centreRadius = diameter / 6.0

                ZStack {
                    // Outer rainbow sweep ring
                    Circle()
                        .strokeBorder(
                            AngularGradient(
                                gradient: Gradient(colors: [.red, .pink, .purple, .blue, .cyan, .green, .yellow, .red]),
                                center: .center
                            ),
                            lineWidth: strokeWidth
                        )
                        .frame(width: diameter - strokeWidth * 0.4, height: diameter - strokeWidth * 0.4)

                    // Centre swatch
                    Circle()
                        .fill(selectedColour.opaqueColor)
                        .frame(width: centreRadius * 2, height: centreRadius * 2)
                        .overlay(
                            Circle().strokeBorder(Color.primary.opacity(0.4), lineWidth: 1.5)
                        )

                    // Hue thumb indicator
                    let angle = (hue - 0.5) * 2.0 * .pi
                    let ringR = max(1.0, outerRadius - strokeWidth / 2.0)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(Color.black.opacity(0.6), lineWidth: 1.5))
                        .offset(
                            x: CGFloat(cos(angle)) * ringR,
                            y: CGFloat(sin(angle)) * ringR
                        )
                }
                .contentShape(Circle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let dx = value.location.x - outerRadius
                            let dy = value.location.y - outerRadius
                            let dist = sqrt(dx * dx + dy * dy)
                            if dist > centreRadius && outerRadius > 0 {
                                // Map angle to HSV hue and radial ring distance to saturation
                                let angleDeg = atan2(dy, -dx) * 180.0 / .pi
                                let deg = ((angleDeg + 180.0).truncatingRemainder(dividingBy: 360.0) + 360.0)
                                    .truncatingRemainder(dividingBy: 360.0)
                                hue = deg / 360.0
                                let radialNorm = max(0.0, min(1.0, (dist - centreRadius) / max(1.0, outerRadius - centreRadius)))
                                saturation = 0.35 + 0.65 * radialNorm
                                updateColour()
                            }
                        }
                )
            }
            .frame(width: 112, height: 112)
        }
    }

    private func updateColour() {
        let c = Self.hsvToRGB(h: hue, s: saturation, v: brightness)
        let preservedAlpha = selectedColour.alpha > 0 ? selectedColour.alpha : (191.0 / 255.0)
        selectedColour = RGBAColour(red: c.r, green: c.g, blue: c.b, alpha: preservedAlpha)
    }

    public static func hsvToRGB(h: Double, s: Double, v: Double) -> (r: Double, g: Double, b: Double) {
        let hh = (h.truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0) * 6.0
        let i = Int(floor(hh))
        let f = hh - Double(i)
        let p = v * (1.0 - s)
        let q = v * (1.0 - f * s)
        let t = v * (1.0 - (1.0 - f) * s)

        switch i % 6 {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }

    public static func rgbToHSV(_ c: RGBAColour) -> (h: Double, s: Double, v: Double)? {
        let maxC = max(c.red, c.green, c.blue)
        let minC = min(c.red, c.green, c.blue)
        let delta = maxC - minC
        let v = maxC
        let s = maxC > 0 ? delta / maxC : 0
        var h = 0.0
        if delta > 0 {
            if maxC == c.red {
                h = ((c.green - c.blue) / delta).truncatingRemainder(dividingBy: 6.0) / 6.0
            } else if maxC == c.green {
                h = (((c.blue - c.red) / delta) + 2.0) / 6.0
            } else {
                h = (((c.red - c.green) / delta) + 4.0) / 6.0
            }
            if h < 0 { h += 1.0 }
        }
        return (h, s, v)
    }
}

public struct StrobeColourPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding public var foregroundARGB: UInt32
    @Binding public var backgroundARGB: UInt32

    @State private var foreground: RGBAColour
    @State private var background: RGBAColour

    public init(foregroundARGB: Binding<UInt32>, backgroundARGB: Binding<UInt32>) {
        self._foregroundARGB = foregroundARGB
        self._backgroundARGB = backgroundARGB
        self._foreground = State(initialValue: RGBAColour(argb: foregroundARGB.wrappedValue))
        self._background = State(initialValue: RGBAColour(argb: backgroundARGB.wrappedValue))
    }

    public var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Live strobe preview
                    TunerPanelFrame(palette: .palette(for: .dark, systemIsDark: true)) {
                        StrobeCanvasView(
                            cents: 0.0,
                            preset: 3,
                            customForeground: foreground.argb,
                            customBackground: background.argb,
                            palette: .palette(for: .dark, systemIsDark: true)
                        )
                        .frame(height: 140)
                    }
                    .frame(height: 156)
                    .padding(.horizontal)

                    HStack(spacing: 24) {
                        HSVColourWheel(colour: $foreground, label: "Foreground")
                        HSVColourWheel(colour: $background, label: "Background")
                    }
                    .padding(.horizontal)

                    RoundedRectangle(cornerRadius: 8)
                        .fill(foreground.opaqueColor)
                        .frame(height: 44)
                        .overlay(
                            Text("Strobe strip preview")
                                .font(.headline)
                                .foregroundColor(background.opaqueColor)
                        )
                        .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .navigationTitle("Custom Colours")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("colourPickerCancelButton")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        foregroundARGB = foreground.argb
                        backgroundARGB = background.argb
                        dismiss()
                    }
                    .accessibilityIdentifier("colourPickerDoneButton")
                }
            }
        }
    }
}
