// SPDX-License-Identifier: GPL-3.0-only
// Ported from org.billthefarmer.tuner.Tuner, SettingsFragment, NumberPickerPreference, ColourPickerPreference

import Foundation

public enum ThemeMode: Int, CaseIterable, Identifiable, Codable {
    case light = 0
    case dark = 1
    case system = 2
    case white = 3
    case black = 4

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .system: return "System"
        case .white: return "White"
        case .black: return "Black"
        }
    }
}

public enum StrobeColourPreset: Int, CaseIterable, Identifiable, Codable {
    case blue = 0
    case olive = 1
    case magenta = 2
    case custom = 3

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .blue: return "Blue/Cyan (default)"
        case .olive: return "Olive/Aquamarine"
        case .magenta: return "Magenta/Yellow"
        case .custom: return "Custom"
        }
    }

    /// Foreground ARGB values ported verbatim from arrays.xml foreground_colours.
    public var foregroundARGB: UInt32 {
        switch self {
        case .blue: return 0xbf0000ff
        case .olive: return 0xbf6f6f00
        case .magenta: return 0xbfff00ff
        case .custom: return 0xbf0000ff
        }
    }

    /// Background ARGB values ported verbatim from arrays.xml background_colours.
    public var backgroundARGB: UInt32 {
        switch self {
        case .blue: return 0xbf00ffff
        case .olive: return 0xbfbfffbf
        case .magenta: return 0xbfffff00
        case .custom: return 0xbf0000ff
        }
    }
}

public struct TransposeOption: Identifiable, Hashable {
    public let offset: Int
    public let label: String

    public var id: Int { offset }

    public static let all: [TransposeOption] = [
        TransposeOption(offset: 6, label: "+6[Key:F\u{266F}]"),
        TransposeOption(offset: 5, label: "+5[Key:F]"),
        TransposeOption(offset: 4, label: "+4[Key:E]"),
        TransposeOption(offset: 3, label: "+3[Key:E\u{266D}]"),
        TransposeOption(offset: 2, label: "+2[Key:D]"),
        TransposeOption(offset: 1, label: "+1[Key:C\u{266F}]"),
        TransposeOption(offset: 0, label: "+0[Key:C]"),
        TransposeOption(offset: -1, label: "-1[Key:B]"),
        TransposeOption(offset: -2, label: "-2[Key:B\u{266D}]"),
        TransposeOption(offset: -3, label: "-3[Key:A]"),
        TransposeOption(offset: -4, label: "-4[Key:A\u{266D}]"),
        TransposeOption(offset: -5, label: "-5[Key:G]"),
        TransposeOption(offset: -6, label: "-6[Key:F\u{266D}]")
    ]

    public static func label(for offset: Int) -> String {
        all.first(where: { $0.offset == offset })?.label ?? "+0[Key:C]"
    }
}

public struct InputSourceOption: Identifiable, Hashable {
    public let value: Int
    public let label: String

    public var id: Int { value }

    public static let all: [InputSourceOption] = [
        InputSourceOption(value: 0, label: "Default audio source"),
        InputSourceOption(value: 1, label: "Microphone audio source"),
        InputSourceOption(value: 5, label: "Microphone audio source with same orientation as camera if available, the main device microphone otherwise"),
        InputSourceOption(value: 9, label: "Microphone audio source tuned for unprocessed (raw) sound if available, behaves like default otherwise")
    ]
}

public struct TunerPreferences: Equatable, Codable {
    public static let defaults = TunerPreferences()

    // Thread / Audio input (Android AudioRecord source index)
    public var inputSource: Int = 0
    public var filter: Bool = false
    public var downsample: Bool = false

    // Display
    public var keepScreenOn: Bool = false
    public var zoom: Bool = true
    public var solfa: Bool = false
    public var bach: Bool = false
    public var multipleNotes: Bool = false

    // Note filters
    public var fundamentalFilter: Bool = false
    public var useNoteFilters: Bool = false
    public var noteFilter: [Bool] = Array(repeating: true, count: 12)
    public var octaveFilter: [Bool] = Array(repeating: true, count: 9)

    // Strobe
    public var strobeEnabled: Bool = false
    public var strobeColourPreset: Int = 0
    public var customForegroundARGB: UInt32 = 0xbfff0000
    public var customBackgroundARGB: UInt32 = 0xbf0000ff

    // Tuning
    public var referenceFrequency: Double = 440.0
    public var transpose: Int = 0
    public var temperamentIndex: Int = 8
    public var keyIndex: Int = 0

    // Theme
    public var theme: Int = Int(ThemeMode.system.rawValue)

    // Optional custom temperament properties
    public var customTemperamentsProps: String = ""

    // Ephemeral / session flags
    public var lockDisplay: Bool = false

    public static let minReferenceFrequency: Double = 400.0
    public static let maxReferenceFrequency: Double = 500.0
    public static let defaultReferenceFrequency: Double = 440.0

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        inputSource = try c.decodeIfPresent(Int.self, forKey: .inputSource) ?? 0
        filter = try c.decodeIfPresent(Bool.self, forKey: .filter) ?? false
        downsample = try c.decodeIfPresent(Bool.self, forKey: .downsample) ?? false
        keepScreenOn = try c.decodeIfPresent(Bool.self, forKey: .keepScreenOn) ?? false
        zoom = try c.decodeIfPresent(Bool.self, forKey: .zoom) ?? true
        solfa = try c.decodeIfPresent(Bool.self, forKey: .solfa) ?? false
        bach = try c.decodeIfPresent(Bool.self, forKey: .bach) ?? false
        multipleNotes = try c.decodeIfPresent(Bool.self, forKey: .multipleNotes) ?? false
        fundamentalFilter = try c.decodeIfPresent(Bool.self, forKey: .fundamentalFilter) ?? false
        useNoteFilters = try c.decodeIfPresent(Bool.self, forKey: .useNoteFilters) ?? false
        noteFilter = try c.decodeIfPresent([Bool].self, forKey: .noteFilter) ?? Array(repeating: true, count: 12)
        octaveFilter = try c.decodeIfPresent([Bool].self, forKey: .octaveFilter) ?? Array(repeating: true, count: 9)
        strobeEnabled = try c.decodeIfPresent(Bool.self, forKey: .strobeEnabled) ?? false
        strobeColourPreset = try c.decodeIfPresent(Int.self, forKey: .strobeColourPreset) ?? 0
        customForegroundARGB = try c.decodeIfPresent(UInt32.self, forKey: .customForegroundARGB) ?? 0xbfff0000
        customBackgroundARGB = try c.decodeIfPresent(UInt32.self, forKey: .customBackgroundARGB) ?? 0xbf0000ff
        referenceFrequency = try c.decodeIfPresent(Double.self, forKey: .referenceFrequency) ?? 440.0
        transpose = try c.decodeIfPresent(Int.self, forKey: .transpose) ?? 0
        temperamentIndex = try c.decodeIfPresent(Int.self, forKey: .temperamentIndex) ?? 8
        keyIndex = try c.decodeIfPresent(Int.self, forKey: .keyIndex) ?? 0
        theme = try c.decodeIfPresent(Int.self, forKey: .theme) ?? Int(ThemeMode.system.rawValue)
        customTemperamentsProps = try c.decodeIfPresent(String.self, forKey: .customTemperamentsProps) ?? ""
        lockDisplay = try c.decodeIfPresent(Bool.self, forKey: .lockDisplay) ?? false
    }

    public var isEqualTemperament: Bool {
        temperamentIndex == TemperamentLibrary.defaultTemper
    }

    /// Returns the selected key; equal temperament forces key index 0 (matching upstream SettingsFragment).
    public var effectiveKeyIndex: Int {
        isEqualTemperament ? 0 : keyIndex
    }

    public func strippedMemoryPayload() -> TunerPreferences {
        var copy = self
        copy.lockDisplay = false
        return copy
    }
}

public final class TunerPreferencesStore {
    private let defaults: UserDefaults
    private let storageKey: String

    public init(defaults: UserDefaults = .standard, storageKey: String = "com.maureranton.tuner.preferences.v1") {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    public func load() -> TunerPreferences {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(TunerPreferences.self, from: data) else {
            return TunerPreferences.defaults
        }
        return decoded
    }

    public func save(_ prefs: TunerPreferences) {
        let cleaned = prefs.strippedMemoryPayload()
        if let encoded = try? JSONEncoder().encode(cleaned) {
            defaults.set(encoded, forKey: storageKey)
        }
    }

    public func reset() {
        defaults.removeObject(forKey: storageKey)
    }
}
