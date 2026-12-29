// SPDX-License-Identifier: GPL-3.0-only
// Tests for preferences persistence, ViewModel state transitions, geometry helpers, and palettes

import XCTest
@testable import TunerCore

@MainActor
final class ViewModelAndSettingsTests: XCTestCase {
    private func makeIsolatedDefaults() -> UserDefaults {
        let suite = "com.maureranton.tuner.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testPreferencesPersistenceRoundTrip() {
        let defaults = makeIsolatedDefaults()
        let store = TunerPreferencesStore(defaults: defaults, storageKey: "test.prefs")
        var prefs = TunerPreferences.defaults
        prefs.referenceFrequency = 432.5
        prefs.temperamentIndex = 19 // Vallotti
        prefs.keyIndex = 2 // D
        prefs.transpose = -2
        prefs.filter = true
        prefs.downsample = true
        prefs.fundamentalFilter = true
        prefs.useNoteFilters = true
        prefs.noteFilter[3] = false
        prefs.octaveFilter[5] = false
        prefs.zoom = false
        prefs.solfa = true
        prefs.multipleNotes = true
        prefs.keepScreenOn = true
        prefs.strobeEnabled = true
        prefs.strobeColourPreset = 3
        prefs.customForegroundARGB = 0xFF112233
        prefs.customBackgroundARGB = 0xFF445566
        prefs.theme = ThemeMode.black.rawValue
        prefs.lockDisplay = true

        store.save(prefs)
        let loaded = store.load()

        XCTAssertEqual(loaded.referenceFrequency, 432.5, accuracy: 1e-6)
        XCTAssertEqual(loaded.temperamentIndex, 19)
        XCTAssertEqual(loaded.keyIndex, 2)
        XCTAssertEqual(loaded.transpose, -2)
        XCTAssertTrue(loaded.filter)
        XCTAssertTrue(loaded.downsample)
        XCTAssertTrue(loaded.fundamentalFilter)
        XCTAssertTrue(loaded.useNoteFilters)
        XCTAssertFalse(loaded.noteFilter[3])
        XCTAssertFalse(loaded.octaveFilter[5])
        XCTAssertFalse(loaded.zoom)
        XCTAssertTrue(loaded.solfa)
        XCTAssertTrue(loaded.multipleNotes)
        XCTAssertTrue(loaded.keepScreenOn)
        XCTAssertTrue(loaded.strobeEnabled)
        XCTAssertEqual(loaded.strobeColourPreset, 3)
        XCTAssertEqual(loaded.customForegroundARGB, 0xFF112233)
        XCTAssertEqual(loaded.customBackgroundARGB, 0xFF445566)
        XCTAssertEqual(loaded.theme, ThemeMode.black.rawValue)
        // lockDisplay is preserved only in memory (stripped in memory payload)
        XCTAssertFalse(loaded.lockDisplay)
    }

    func testViewModelTogglesAndToastMessages() {
        let store = TunerPreferencesStore(defaults: makeIsolatedDefaults(), storageKey: "vm.prefs")
        let vm = TunerViewModel(store: store, captureProvider: SyntheticAudioCaptureProvider(), isUITestMode: true)

        vm.toggleFilter()
        XCTAssertTrue(vm.preferences.filter)
        XCTAssertEqual(vm.toastMessage, "Audio filter on")

        vm.toggleFilter()
        XCTAssertFalse(vm.preferences.filter)
        XCTAssertEqual(vm.toastMessage, "Audio filter off")

        vm.toggleZoom()
        XCTAssertFalse(vm.preferences.zoom) // default true
        XCTAssertEqual(vm.toastMessage, "Spectrum zoom off")

        vm.toggleLock()
        XCTAssertTrue(vm.preferences.lockDisplay)
        XCTAssertEqual(vm.toastMessage, "Display lock on")

        vm.toggleStrobeOrStaff()
        XCTAssertTrue(vm.preferences.strobeEnabled)
        XCTAssertEqual(vm.toastMessage, "Strobe on")

        vm.toggleScreen()
        XCTAssertTrue(vm.preferences.keepScreenOn)
        XCTAssertTrue(vm.screenShouldStayAwake)

        vm.toggleFundamental()
        XCTAssertTrue(vm.preferences.fundamentalFilter)

        vm.toggleDownsample()
        XCTAssertTrue(vm.preferences.downsample)

        vm.toggleMultipleNotes()
        XCTAssertTrue(vm.preferences.multipleNotes)
    }

    func testEqualTemperamentForcesKeyZeroAndSolfaResetsBach() {
        let store = TunerPreferencesStore(defaults: makeIsolatedDefaults(), storageKey: "rules.prefs")
        let vm = TunerViewModel(store: store, captureProvider: SyntheticAudioCaptureProvider(), isUITestMode: true)

        vm.updatePreferences {
            $0.temperamentIndex = 2 // Werckmeister III
            $0.keyIndex = 7 // G
        }
        XCTAssertEqual(vm.preferences.effectiveKeyIndex, 7)

        // Switching back to equal temperament must reset key index to 0
        vm.updatePreferences { $0.temperamentIndex = TemperamentLibrary.defaultTemper }
        XCTAssertEqual(vm.preferences.keyIndex, 0)
        XCTAssertEqual(vm.preferences.effectiveKeyIndex, 0)

        // Enabling solfa while bach is true must reset bach
        vm.updatePreferences {
            $0.bach = true
            $0.solfa = true
        }
        XCTAssertTrue(vm.preferences.solfa)
        XCTAssertFalse(vm.preferences.bach)
    }

    func testReferenceFrequencyClampedToValidRange() {
        let store = TunerPreferencesStore(defaults: makeIsolatedDefaults(), storageKey: "ref.prefs")
        let vm = TunerViewModel(store: store, captureProvider: SyntheticAudioCaptureProvider(), isUITestMode: true)

        vm.updatePreferences { $0.referenceFrequency = 350.0 }
        XCTAssertEqual(vm.preferences.referenceFrequency, 400.0, accuracy: 1e-6)

        vm.updatePreferences { $0.referenceFrequency = 600.0 }
        XCTAssertEqual(vm.preferences.referenceFrequency, 500.0, accuracy: 1e-6)

        vm.updatePreferences { $0.referenceFrequency = 432.0 }
        XCTAssertEqual(vm.preferences.referenceFrequency, 432.0, accuracy: 1e-6)
    }

    func testTemperamentBannerTextOmitsKeyOnEqual() {
        let store = TunerPreferencesStore(defaults: makeIsolatedDefaults(), storageKey: "banner.prefs")
        let vm = TunerViewModel(store: store, captureProvider: SyntheticAudioCaptureProvider(), isUITestMode: true)

        vm.updatePreferences { $0.temperamentIndex = 8 }
        XCTAssertEqual(vm.temperamentBannerText(), "Equal Temperament")

        vm.updatePreferences {
            $0.temperamentIndex = 19
            $0.keyIndex = 2
        }
        XCTAssertEqual(vm.temperamentBannerText(), "Vallotti  D")
    }

    func testViewModelProcessesSyntheticCaptureAndFormatsDisplay() {
        let store = TunerPreferencesStore(defaults: makeIsolatedDefaults(), storageKey: "proc.prefs")
        let provider = SyntheticAudioCaptureProvider(frequency: 440.0)
        let vm = TunerViewModel(store: store, captureProvider: provider, isUITestMode: true)

        let longTone = SignalTestGenerator.sine(frequency: 440.0, count: TunerEngine.samples + 5 * TunerEngine.step)
        var offset = 0
        while offset < longTone.count {
            let take = min(TunerEngine.step, longTone.count - offset)
            vm.handleSamples(Array(longTone[offset..<(offset + take)]), sampleRate: TunerEngine.rate)
            offset += take
        }
        XCTAssertEqual(vm.snapshot.frequency, 440.0, accuracy: 0.5)
        XCTAssertEqual(vm.snapshot.note, 57) // A4 in upstream 57-based numbering

        let parts = vm.formattedNoteParts(noteNumber: 57, transpose: 0, solfa: false, bach: false)
        XCTAssertEqual(parts.primary, "A")
        XCTAssertEqual(parts.accidental, "")
        XCTAssertEqual(parts.octave, 4)

        let solfaParts = vm.formattedNoteParts(noteNumber: 48, transpose: 0, solfa: true, bach: false)
        XCTAssertEqual(solfaParts.primary, "Do")
        XCTAssertEqual(solfaParts.octave, 4)

        let bachParts = vm.formattedNoteParts(noteNumber: 59, transpose: 0, solfa: false, bach: true)
        XCTAssertEqual(bachParts.primary, "H")
        XCTAssertEqual(bachParts.octave, 4)

        vm.copyResultsToClipboard()
        XCTAssertFalse(vm.clipboardContent.isEmpty)
        XCTAssertEqual(vm.toastMessage, "Data copied to clipboard")
    }

    func testDisplayGeometryAndPaletteHelpers() {
        // Staff note layout wrapping (upstream 57-based numbering: C5 = 60, C#5 = 61)
        let c5 = StaffNoteLayout.compute(noteNumber: 60, transpose: 0)
        XCTAssertEqual(c5.index, 0)
        XCTAssertEqual(c5.wrappedOctave, 5)
        XCTAssertEqual(c5.accidentalKind, StaffNoteLayout.natural)

        let cs5 = StaffNoteLayout.compute(noteNumber: 61, transpose: 0)
        XCTAssertEqual(cs5.accidentalKind, StaffNoteLayout.sharp)

        // Meter clamping
        XCTAssertEqual(MeterGeometry.normalizedNeedle(cents: 100.0), 1.0)
        XCTAssertEqual(MeterGeometry.normalizedNeedle(cents: -100.0), -1.0)
        XCTAssertEqual(MeterGeometry.normalizedNeedle(cents: 25.0), 0.5, accuracy: 1e-9)

        // Strobe band modes
        XCTAssertEqual(StrobeGeometry.bandMode(band: 0, cents: 10.0), 0)
        XCTAssertEqual(StrobeGeometry.bandMode(band: 0, cents: 25.0), 1)
        XCTAssertEqual(StrobeGeometry.bandMode(band: 0, cents: 35.0), 2)
        XCTAssertEqual(StrobeGeometry.bandMode(band: 0, cents: 45.0), 3)

        // Signal VU bar fraction
        XCTAssertEqual(SignalMeterGeometry.barFraction(signal: 0.0), 0.0)
        XCTAssertEqual(SignalMeterGeometry.barFraction(signal: 0.01), 1.0, accuracy: 1e-6)
        XCTAssertEqual(SignalMeterGeometry.barFraction(signal: 0.1), 0.5, accuracy: 1e-6)

        // Strobe colour ARGB resolution
        let resolved = StrobeColourResolver.resolve(preset: 0, customForeground: 0, customBackground: 0)
        XCTAssertNotNil(resolved.foreground)
        let parsed = RGBAColour(argb: 0xbf0000ff)
        XCTAssertEqual(parsed.alpha, 191.0 / 255.0, accuracy: 1e-3)
        XCTAssertEqual(parsed.blue, 1.0, accuracy: 1e-3)
        XCTAssertEqual(parsed.red, 0.0, accuracy: 1e-3)
    }
}
