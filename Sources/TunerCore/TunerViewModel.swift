// SPDX-License-Identifier: GPL-3.0-only
// TunerViewModel managing DSP engine, preferences, display toggles, clipboard and state

import Foundation
import Combine

@MainActor
public final class TunerViewModel: ObservableObject {
    // Published preferences & toggles
    @Published public var preferences: TunerPreferences
    @Published public var snapshot: TunerSnapshot = TunerSnapshot()
    @Published public var waveformSamples: [Double] = [Double](repeating: 0.0, count: TunerEngine.samples)
    @Published public var isRunning: Bool = false
    @Published public var audioError: String?
    @Published public var toastMessage: String?
    @Published public var screenShouldStayAwake: Bool = false
    @Published public var clipboardContent: String = ""

    // Temperament list including custom loaded entries
    @Published public var temperaments: [Temperament] = TemperamentLibrary.builtins

    private let engine: TunerEngine
    private let store: TunerPreferencesStore
    private var captureProvider: AudioCaptureProvider
    private let isUITestMode: Bool
    private var toastDismissTask: Task<Void, Never>?
    public var copyToClipboard: (String) -> Void

    public init(
        store: TunerPreferencesStore = TunerPreferencesStore(),
        captureProvider: AudioCaptureProvider? = nil,
        isUITestMode: Bool = ProcessInfo.processInfo.arguments.contains("-UITestMode"),
        copyToClipboard: @escaping (String) -> Void = { _ in }
    ) {
        self.store = store
        self.isUITestMode = isUITestMode
        self.copyToClipboard = copyToClipboard
        self.engine = TunerEngine()
        let initialPrefs = store.load()
        self.preferences = initialPrefs
        self.temperaments = TemperamentLibrary.loadTemperaments(customProps: initialPrefs.customTemperamentsProps)
        self.captureProvider = captureProvider ?? SyntheticAudioCaptureProvider()
        self.screenShouldStayAwake = initialPrefs.keepScreenOn
        syncEngineConfig()
        bindCaptureProvider()
    }

    public var engineSpectrum: [Double] {
        engine.xa
    }

    public var engineWaveformShort: [Int16] {
        Array(engine.data.prefix(TunerEngine.step))
    }

    private func bindCaptureProvider() {
        captureProvider.onSamples = { [weak self] samples, sampleRate in
            Task { @MainActor [weak self] in
                self?.handleSamples(samples, sampleRate: sampleRate)
            }
        }
        captureProvider.onError = { [weak self] error in
            Task { @MainActor [weak self] in
                self?.handleAudioError(error)
            }
        }
    }

    public func replaceCaptureProvider(_ provider: AudioCaptureProvider) {
        captureProvider.stop()
        captureProvider = provider
        bindCaptureProvider()
        isRunning = false
        if shouldStartAudio {
            startAudio()
        }
    }

    public var shouldStartAudio: Bool {
        // In UI test mode without mic permission, synthetic provider runs safely.
        // With live mic provider, UI tests can still exercise controls immediately via snapshot fallback.
        true
    }

    public func startAudio() {
        syncEngineConfig()
        captureProvider.requestPermissionIfNeeded { [weak self] granted in
            guard let self else { return }
            guard granted else {
                self.handleAudioError(.permissionDenied)
                return
            }
            do {
                try self.captureProvider.start()
                self.isRunning = true
                self.audioError = nil
            } catch {
                self.isRunning = false
                self.audioError = error.localizedDescription
            }
        }
    }

    public func stopAudio() {
        captureProvider.stop()
        isRunning = false
    }

    public func handleSamples(_ samples: [Int16], sampleRate: Int) {
        if engine.sampleRate != sampleRate {
            engine.updateSampleRate(sampleRate)
        }
        let newSnapshot = engine.process(samples: samples)
        if !preferences.lockDisplay {
            snapshot = newSnapshot
            // Downsample waveform for scope display (step = 1024 samples)
            let step = TunerEngine.step
            waveformSamples = engine.data.prefix(step).map { Double($0) }
        }
    }

    public func handleAudioError(_ error: AudioCaptureError) {
        audioError = error.localizedDescription
        isRunning = false
    }

    public func syncEngineConfig() {
        let activeKey = preferences.effectiveKeyIndex
        let ratios: [Double]
        if preferences.temperamentIndex >= 0 && preferences.temperamentIndex < temperaments.count {
            let list = temperaments[preferences.temperamentIndex].ratios
            if list.count >= 12 {
                ratios = Array(list.prefix(12))
            } else {
                ratios = TemperamentLibrary.builtinRatios[TemperamentLibrary.equalIndex]
            }
        } else {
            ratios = TemperamentLibrary.builtinRatios[TemperamentLibrary.equalIndex]
        }

        var cfg = TunerEngineConfiguration()
        cfg.referenceFrequency = preferences.referenceFrequency
        cfg.temperamentRatios = ratios
        cfg.key = activeKey
        cfg.transpose = preferences.transpose
        cfg.filter = preferences.filter
        cfg.downsample = preferences.downsample
        cfg.fundamentalFilter = preferences.fundamentalFilter
        cfg.useNoteFilters = preferences.useNoteFilters
        cfg.noteFilter = preferences.noteFilter
        cfg.octaveFilter = preferences.octaveFilter
        cfg.lock = preferences.lockDisplay
        engine.config = cfg
        captureProvider.inputSource = preferences.inputSource
    }

    public func savePreferences() {
        store.save(preferences)
    }

    public func reloadTemperaments() {
        temperaments = TemperamentLibrary.loadTemperaments(customProps: preferences.customTemperamentsProps)
        if preferences.temperamentIndex >= temperaments.count {
            preferences.temperamentIndex = TemperamentLibrary.defaultTemper
        }
        syncEngineConfig()
    }

    public func updatePreferences(_ mutate: (inout TunerPreferences) -> Void) {
        mutate(&preferences)
        // Match upstream SettingsFragment: reset bach if solfa enabled
        if preferences.solfa && preferences.bach {
            preferences.bach = false
        }
        // Match upstream SettingsFragment: equal temperament forces key 0
        if preferences.temperamentIndex == TemperamentLibrary.defaultTemper {
            preferences.keyIndex = 0
        }
        preferences.referenceFrequency = max(
            TunerPreferences.minReferenceFrequency,
            min(TunerPreferences.maxReferenceFrequency, preferences.referenceFrequency)
        )
        screenShouldStayAwake = preferences.keepScreenOn
        syncEngineConfig()
        savePreferences()
    }

    // MARK: - Upstream single-tap actions

    public func toggleFilter() {
        updatePreferences { $0.filter.toggle() }
        showToast(preferences.filter ? "Audio filter on" : "Audio filter off")
    }

    public func toggleZoom() {
        updatePreferences { $0.zoom.toggle() }
        showToast(preferences.zoom ? "Spectrum zoom on" : "Spectrum zoom off")
    }

    public func toggleLock() {
        updatePreferences { $0.lockDisplay.toggle() }
        showToast(preferences.lockDisplay ? "Display lock on" : "Display lock off")
    }

    public func toggleStrobeOrStaff() {
        updatePreferences { $0.strobeEnabled.toggle() }
        showToast(preferences.strobeEnabled ? "Strobe on" : "Strobe off")
    }

    public func toggleScreen() {
        updatePreferences { $0.keepScreenOn.toggle() }
        screenShouldStayAwake = preferences.keepScreenOn
        showToast(preferences.keepScreenOn ? "Keep screen on" : "Don't keep screen on")
    }

    // MARK: - Upstream long-press actions

    public func toggleFundamental() {
        updatePreferences { $0.fundamentalFilter.toggle() }
        showToast(preferences.fundamentalFilter ? "Fundamental filter on" : "Fundamental filter off")
    }

    public func toggleDownsample() {
        updatePreferences { $0.downsample.toggle() }
        showToast(preferences.downsample ? "Downsampling on" : "Downsampling off")
    }

    public func toggleMultipleNotes() {
        updatePreferences { $0.multipleNotes.toggle() }
        showToast(preferences.multipleNotes ? "Multiple notes on" : "Multiple notes off")
    }

    public func cycleTheme() {
        let next = (preferences.theme + 1) % ThemeMode.allCases.count
        updatePreferences { $0.theme = next }
        if let mode = ThemeMode(rawValue: next) {
            showToast("Theme: \(mode.displayName)")
        }
    }

    public func copyResultsToClipboard() {
        let text = engine.formattedClipboardText(for: snapshot, multiple: preferences.multipleNotes)
        clipboardContent = text
        copyToClipboard(text)
        showToast("Data copied to clipboard")
    }

    public func temperamentBannerText() -> String {
        let names = temperaments
        let name = (preferences.temperamentIndex >= 0 && preferences.temperamentIndex < names.count)
            ? names[preferences.temperamentIndex].name
            : "Equal Temperament"
        if preferences.temperamentIndex == TemperamentLibrary.defaultTemper {
            return name
        }
        let keyIdx = max(0, min(TemperamentLibrary.noteNames.count - 1, preferences.effectiveKeyIndex))
        return "\(name)  \(TemperamentLibrary.noteNames[keyIdx])"
    }

    // MARK: - Formatting helpers for displays

    public func formattedNoteParts(noteNumber: Int, transpose: Int, solfa: Bool, bach: Bool) -> (primary: String, accidental: String, octave: Int) {
        let octave = 12
        let idx = ((noteNumber - transpose + octave) % octave + octave) % octave
        let oct = (noteNumber - transpose) / octave

        let notes = ["C", "C", "D", "E", "E", "F", "F", "G", "A", "A", "B", "B"]
        let bachs = ["C", "C", "D", "E", "E", "F", "F", "G", "A", "A", "B", "H"]
        let solfaNames = ["Do", "Do", "Re", "Mi", "Mi", "Fa", "Fa", "Sol", "La", "La", "Si", "Si"]
        let sharps = ["", "\u{266F}", "", "\u{266D}", "", "", "\u{266F}", "", "\u{266D}", "", "\u{266D}", ""]
        let bachFlats = ["", "\u{266F}", "", "\u{266D}", "", "", "\u{266F}", "", "\u{266D}", "", "", ""]

        let primary: String
        if solfa {
            primary = solfaNames[idx]
        } else if bach {
            primary = bachs[idx]
        } else {
            primary = notes[idx]
        }
        let accidental = bach ? bachFlats[idx] : sharps[idx]
        return (primary, accidental, oct)
    }

    public func formattedCents(_ value: Double) -> String {
        String(format: "%+5.2f\u{00A2}", value)
    }

    public func formattedHz(_ value: Double) -> String {
        String(format: "%4.2fHz", value)
    }

    public func formattedSignedHz(_ value: Double) -> String {
        String(format: "%+5.2fHz", value)
    }

    public func showToast(_ message: String) {
        toastDismissTask?.cancel()
        toastMessage = message
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if !Task.isCancelled {
                self?.toastMessage = nil
            }
        }
    }
}
