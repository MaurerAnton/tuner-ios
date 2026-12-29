// SPDX-License-Identifier: GPL-3.0-only
// Complete colour palette and ARGB utilities matching upstream Tuner themes and strobe colours

import Foundation
import SwiftUI

public struct RGBAColour: Equatable, Hashable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// Parse Android ARGB hex integer (e.g. 0xbf0000ff) into normalized RGBA components.
    public init(argb: UInt32) {
        let a = Double((argb >> 24) & 0xFF) / 255.0
        let r = Double((argb >> 16) & 0xFF) / 255.0
        let g = Double((argb >> 8) & 0xFF) / 255.0
        let b = Double(argb & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: a)
    }

    public var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    public var opaqueColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: 1.0)
    }

    public var argb: UInt32 {
        let a = UInt32(max(0, min(255, Int((alpha * 255.0).rounded()))))
        let r = UInt32(max(0, min(255, Int((red * 255.0).rounded()))))
        let g = UInt32(max(0, min(255, Int((green * 255.0).rounded()))))
        let b = UInt32(max(0, min(255, Int((blue * 255.0).rounded()))))
        return (a << 24) | (r << 16) | (g << 8) | b
    }
}

public struct TunerPalette: Equatable {
    public let isDarkStyle: Bool
    public let background: Color
    public let panelBackground: Color
    public let textPrimary: Color
    public let textSecondary: Color
    public let outline: Color
    public let graticuleGreen: Color
    public let traceGreen: Color
    public let traceFillGreen: Color
    public let accentYellow: Color
    public let toolbarBackground: Color
    public let toolbarForeground: Color
    public let lockBitmapTint: Color

    public static func palette(for mode: ThemeMode, systemIsDark: Bool) -> TunerPalette {
        switch mode {
        case .light:
            return TunerPalette(
                isDarkStyle: false,
                background: Color(red: 0.98, green: 0.98, blue: 0.99),
                panelBackground: Color(red: 0.94, green: 0.95, blue: 0.97),
                textPrimary: Color(red: 0.05, green: 0.05, blue: 0.08),
                textSecondary: Color(red: 0.35, green: 0.38, blue: 0.42),
                outline: Color(red: 0.46, green: 0.46, blue: 0.46),
                graticuleGreen: Color(red: 0.0, green: 0.50, blue: 0.0),
                traceGreen: Color(red: 0.0, green: 0.85, blue: 0.0),
                traceFillGreen: Color(red: 0.0, green: 1.0, blue: 0.0).opacity(0.25),
                accentYellow: Color(red: 0.90, green: 0.78, blue: 0.0),
                toolbarBackground: Color(red: 0.16, green: 0.20, blue: 0.28),
                toolbarForeground: Color.white,
                lockBitmapTint: Color(red: 0.15, green: 0.15, blue: 0.18)
            )
        case .dark, .system:
            let dark = (mode == .dark) || systemIsDark
            if dark {
                return TunerPalette(
                    isDarkStyle: true,
                    background: Color(red: 0.08, green: 0.09, blue: 0.12),
                    panelBackground: Color(red: 0.13, green: 0.14, blue: 0.18),
                    textPrimary: Color(red: 0.96, green: 0.96, blue: 0.98),
                    textSecondary: Color(red: 0.70, green: 0.74, blue: 0.80),
                    outline: Color(red: 0.42, green: 0.44, blue: 0.48),
                    graticuleGreen: Color(red: 0.0, green: 0.50, blue: 0.0),
                    traceGreen: Color(red: 0.0, green: 0.90, blue: 0.0),
                    traceFillGreen: Color(red: 0.0, green: 1.0, blue: 0.0).opacity(0.25),
                    accentYellow: Color(red: 1.0, green: 0.92, blue: 0.0),
                    toolbarBackground: Color(red: 0.12, green: 0.15, blue: 0.21),
                    toolbarForeground: Color.white,
                    lockBitmapTint: Color(red: 0.92, green: 0.92, blue: 0.95)
                )
            }
            return palette(for: .light, systemIsDark: false)
        case .white:
            return TunerPalette(
                isDarkStyle: false,
                background: Color.white,
                panelBackground: Color(red: 0.96, green: 0.96, blue: 0.96),
                textPrimary: Color.black,
                textSecondary: Color(red: 0.28, green: 0.28, blue: 0.28),
                outline: Color(red: 0.50, green: 0.50, blue: 0.50),
                graticuleGreen: Color(red: 0.0, green: 0.50, blue: 0.0),
                traceGreen: Color(red: 0.0, green: 0.78, blue: 0.0),
                traceFillGreen: Color(red: 0.0, green: 1.0, blue: 0.0).opacity(0.22),
                accentYellow: Color(red: 0.85, green: 0.68, blue: 0.0),
                toolbarBackground: Color(red: 0.92, green: 0.93, blue: 0.95),
                toolbarForeground: Color.black,
                lockBitmapTint: Color.black
            )
        case .black:
            return TunerPalette(
                isDarkStyle: true,
                background: Color.black,
                panelBackground: Color(red: 0.06, green: 0.06, blue: 0.07),
                textPrimary: Color.white,
                textSecondary: Color(red: 0.75, green: 0.75, blue: 0.78),
                outline: Color(red: 0.40, green: 0.40, blue: 0.42),
                graticuleGreen: Color(red: 0.0, green: 0.50, blue: 0.0),
                traceGreen: Color(red: 0.0, green: 0.95, blue: 0.0),
                traceFillGreen: Color(red: 0.0, green: 1.0, blue: 0.0).opacity(0.25),
                accentYellow: Color(red: 1.0, green: 0.92, blue: 0.0),
                toolbarBackground: Color.black,
                toolbarForeground: Color.white,
                lockBitmapTint: Color.white
            )
        }
    }
}

public enum StrobeColourResolver {
    /// Average RGB color matching upstream Strobe.createShaders smallBlurGradient intermediate colour.
    public static func intermediateColour(argb: UInt32) -> RGBAColour {
        let a = (argb >> 24) & 0xFF
        let r = (argb >> 16) & 0xFF
        let g = (argb >> 8) & 0xFF
        let b = argb & 0xFF
        return RGBAColour(
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            alpha: Double(a) / 255.0
        )
    }

    public static func resolve(
        preset: Int,
        customForeground: UInt32,
        customBackground: UInt32
    ) -> (foreground: Color, background: Color, mid: Color) {
        let fgArg: UInt32
        let bgArg: UInt32
        if preset >= StrobeColourPreset.custom.rawValue {
            fgArg = customForeground
            bgArg = customBackground
        } else if let p = StrobeColourPreset(rawValue: preset) {
            fgArg = p.foregroundARGB
            bgArg = p.backgroundARGB
        } else {
            fgArg = StrobeColourPreset.blue.foregroundARGB
            bgArg = StrobeColourPreset.blue.backgroundARGB
        }
        let fg = RGBAColour(argb: fgArg)
        let bg = RGBAColour(argb: bgArg)
        let midR = (fg.red + bg.red) / 2.0
        let midG = (fg.green + bg.green) / 2.0
        let midB = (fg.blue + bg.blue) / 2.0
        let mid = RGBAColour(red: midR, green: midG, blue: midB, alpha: 191.0 / 255.0)
        return (fg.opaqueColor, bg.opaqueColor, mid.color)
    }
}
