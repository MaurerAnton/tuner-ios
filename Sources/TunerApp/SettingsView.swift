// SPDX-License-Identifier: GPL-3.0-only
// Complete Settings screen ported from res/xml/preferences.xml and SettingsFragment.java

import SwiftUI
import UniformTypeIdentifiers
import TunerCore

public struct SettingsView: View {
    @ObservedObject public var viewModel: TunerViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var systemScheme

    @State private var showCustomTemperamentImporter = false
    @State private var showAbout = false
    @State private var showColourPicker = false
    @State private var showLicence = false
    @State private var importFeedback: String?

    public init(viewModel: TunerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationView {
            Form {
                // MARK: Input
                Section(header: Text("Input")) {
                    Picker("Input source", selection: Binding(
                        get: { viewModel.preferences.inputSource },
                        set: { newVal in
                            viewModel.updatePreferences { $0.inputSource = newVal }
                        }
                    )) {
                        ForEach(InputSourceOption.all) { option in
                            Text(option.label).tag(option.value)
                        }
                    }
                    .accessibilityIdentifier("prefInputPicker")

                    Toggle(isOn: Binding(
                        get: { viewModel.preferences.filter },
                        set: { newVal in
                            viewModel.updatePreferences { $0.filter = newVal }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Audio filter")
                            Text("Filter input audio")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .accessibilityIdentifier("prefFilterToggle")

                    Toggle(isOn: Binding(
                        get: { viewModel.preferences.downsample },
                        set: { newVal in
                            viewModel.updatePreferences { $0.downsample = newVal }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Downsample")
                            Text("Downsample input before analysis")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .accessibilityIdentifier("prefDownsampleToggle")
                }

                // MARK: Display
                Section(header: Text("Display")) {
                    Toggle(isOn: Binding(
                        get: { viewModel.preferences.keepScreenOn },
                        set: { newVal in
                            viewModel.updatePreferences { $0.keepScreenOn = newVal }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Screen")
                            Text("Keep screen on")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .accessibilityIdentifier("prefScreenToggle")

                    Toggle(isOn: Binding(
                        get: { viewModel.preferences.zoom },
                        set: { newVal in
                            viewModel.updatePreferences { $0.zoom = newVal }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Zoom spectrum")
                            Text("Zoom in to current note on spectrum display")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .accessibilityIdentifier("prefZoomToggle")

                    Toggle(isOn: Binding(
                        get: { viewModel.preferences.solfa },
                        set: { newVal in
                            viewModel.updatePreferences { $0.solfa = newVal }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Solf\u{00E8}ge")
                            Text("Use solf\u{00E8}ge (DoReMi)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .accessibilityIdentifier("prefSolfaToggle")

                    Toggle(isOn: Binding(
                        get: { viewModel.preferences.bach },
                        set: { newVal in
                            viewModel.updatePreferences { $0.bach = newVal }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Bach")
                            Text("Use Bach (ABHC)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .disabled(viewModel.preferences.solfa)
                    .accessibilityIdentifier("prefBachToggle")

                    Toggle(isOn: Binding(
                        get: { viewModel.preferences.multipleNotes },
                        set: { newVal in
                            viewModel.updatePreferences { $0.multipleNotes = newVal }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Multiple notes")
                            Text("Show multiple notes on display")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .accessibilityIdentifier("prefMultipleToggle")

                    NavigationLink {
                        NoteFiltersView(viewModel: viewModel)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Note filter")
                            Text("Note filter settings")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .accessibilityIdentifier("prefNoteFilterLink")
                }

                // MARK: Strobe
                Section(header: Text("Strobe")) {
                    Toggle(isOn: Binding(
                        get: { viewModel.preferences.strobeEnabled },
                        set: { newVal in
                            viewModel.updatePreferences { $0.strobeEnabled = newVal }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Strobe")
                            Text("Show the strobe display")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .accessibilityIdentifier("prefStrobeToggle")

                    Picker("Strobe colours", selection: Binding(
                        get: { viewModel.preferences.strobeColourPreset },
                        set: { newVal in
                            viewModel.updatePreferences { $0.strobeColourPreset = newVal }
                        }
                    )) {
                        ForEach(StrobeColourPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset.rawValue)
                        }
                    }
                    .disabled(!viewModel.preferences.strobeEnabled)
                    .accessibilityIdentifier("prefStrobeColourPicker")

                    Button {
                        showColourPicker = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Custom")
                                    .foregroundColor(viewModel.preferences.strobeColourPreset == 3 ? .primary : .secondary)
                                Text("Custom colours")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(RGBAColour(argb: viewModel.preferences.customForegroundARGB).opaqueColor)
                                    .frame(width: 18, height: 18)
                                    .overlay(Circle().strokeBorder(Color.secondary, lineWidth: 1))
                                Circle()
                                    .fill(RGBAColour(argb: viewModel.preferences.customBackgroundARGB).opaqueColor)
                                    .frame(width: 18, height: 18)
                                    .overlay(Circle().strokeBorder(Color.secondary, lineWidth: 1))
                            }
                        }
                    }
                    .disabled(!viewModel.preferences.strobeEnabled || viewModel.preferences.strobeColourPreset != 3)
                    .accessibilityIdentifier("prefCustomColourButton")
                }

                // MARK: Reference
                Section(header: Text("Reference")) {
                    NavigationLink {
                        ReferenceFrequencyPickerView(viewModel: viewModel)
                    } label: {
                        HStack {
                            Text("Reference")
                            Spacer()
                            Text(String(format: "%.2fHz", viewModel.preferences.referenceFrequency))
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                                .accessibilityIdentifier("prefReferenceSummary")
                        }
                    }
                    .accessibilityIdentifier("prefReferenceLink")

                    Picker("Transpose", selection: Binding(
                        get: { viewModel.preferences.transpose },
                        set: { newVal in
                            viewModel.updatePreferences { $0.transpose = newVal }
                        }
                    )) {
                        ForEach(TransposeOption.all) { opt in
                            Text(opt.label).tag(opt.offset)
                        }
                    }
                    .accessibilityIdentifier("prefTransposePicker")
                }

                // MARK: Temperament
                Section(header: Text("Temperament")) {
                    Picker("Temperament", selection: Binding(
                        get: { viewModel.preferences.temperamentIndex },
                        set: { newVal in
                            viewModel.updatePreferences { $0.temperamentIndex = newVal }
                        }
                    )) {
                        ForEach(viewModel.temperaments) { temp in
                            Text(temp.name).tag(temp.id)
                        }
                    }
                    .accessibilityIdentifier("prefTemperamentPicker")

                    Picker("Key", selection: Binding(
                        get: { viewModel.preferences.effectiveKeyIndex },
                        set: { newVal in
                            viewModel.updatePreferences { $0.keyIndex = newVal }
                        }
                    )) {
                        ForEach(0..<TemperamentLibrary.noteNames.count, id: \.self) { idx in
                            Text(TemperamentLibrary.noteNames[idx]).tag(idx)
                        }
                    }
                    .disabled(viewModel.preferences.isEqualTemperament)
                    .accessibilityIdentifier("prefKeyPicker")

                    Button {
                        showCustomTemperamentImporter = true
                    } label: {
                        Label("Load custom", systemImage: "doc.badge.plus")
                    }
                    .accessibilityIdentifier("prefLoadCustomButton")

                    if let feedback = importFeedback {
                        Text(feedback)
                            .font(.caption)
                            .foregroundColor(.green)
                            .accessibilityIdentifier("customTemperamentFeedback")
                    }
                }

                // MARK: Theme
                Section(header: Text("Theme")) {
                    Picker("Theme", selection: Binding(
                        get: { viewModel.preferences.theme },
                        set: { newVal in
                            viewModel.updatePreferences { $0.theme = newVal }
                        }
                    )) {
                        ForEach(ThemeMode.allCases) { mode in
                            Text(mode.displayName).tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("prefThemePicker")
                }

                // MARK: About
                Section(header: Text("About")) {
                    Button {
                        showAbout = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("About")
                                Text("Version \(AboutInfo.version)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "info.circle")
                                .foregroundColor(.accentColor)
                        }
                    }
                    .accessibilityIdentifier("prefAboutButton")

                    Button {
                        showLicence = true
                    } label: {
                        Label("Licence GNU GPLv3", systemImage: "doc.text")
                    }
                    .accessibilityIdentifier("prefLicenceButton")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("settingsDoneButton")
                }
            }
            .sheet(isPresented: $showColourPicker) {
                StrobeColourPickerSheet(
                    foregroundARGB: Binding(
                        get: { viewModel.preferences.customForegroundARGB },
                        set: { newVal in
                            viewModel.updatePreferences { $0.customForegroundARGB = newVal }
                        }
                    ),
                    backgroundARGB: Binding(
                        get: { viewModel.preferences.customBackgroundARGB },
                        set: { newVal in
                            viewModel.updatePreferences { $0.customBackgroundARGB = newVal }
                        }
                    )
                )
            }
            .sheet(isPresented: $showAbout) {
                AboutView()
            }
            .sheet(isPresented: $showLicence) {
                LicenceView()
            }
            .fileImporter(
                isPresented: $showCustomTemperamentImporter,
                allowedContentTypes: [.plainText, .text, .data],
                allowsMultipleSelection: false
            ) { result in
                handleImportedFile(result)
            }
        }
        .preferredColorScheme(preferredColorScheme)
    }

    private var preferredColorScheme: ColorScheme? {
        switch ThemeMode(rawValue: viewModel.preferences.theme) ?? .system {
        case .light, .white: return .light
        case .dark, .black: return .dark
        case .system: return nil
        }
    }

    private func handleImportedFile(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                let parsed = TemperamentLibrary.parseCustomProperties(text)
                viewModel.updatePreferences { $0.customTemperamentsProps = text }
                viewModel.reloadTemperaments()
                importFeedback = "Loaded \(parsed.count) custom temperament(s)"
            } catch {
                importFeedback = "Failed to read file: \(error.localizedDescription)"
            }
        case .failure(let error):
            importFeedback = "Import cancelled: \(error.localizedDescription)"
        }
    }
}

// MARK: - Note & Octave Filters Sub-Screen

public struct NoteFiltersView: View {
    @ObservedObject public var viewModel: TunerViewModel

    public init(viewModel: TunerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Form {
            Section {
                Toggle("Fundamental filter", isOn: Binding(
                    get: { viewModel.preferences.fundamentalFilter },
                    set: { v in viewModel.updatePreferences { $0.fundamentalFilter = v } }
                ))
                .accessibilityIdentifier("prefFundamentalToggle")

                Toggle("Note filters", isOn: Binding(
                    get: { viewModel.preferences.useNoteFilters },
                    set: { v in viewModel.updatePreferences { $0.useNoteFilters = v } }
                ))
                .accessibilityIdentifier("prefUseNoteFiltersToggle")
            }

            Section(header: Text("Note filter")) {
                ForEach(0..<12, id: \.self) { idx in
                    Toggle(
                        TemperamentLibrary.noteNames[idx],
                        isOn: Binding(
                            get: { viewModel.preferences.noteFilter[idx] },
                            set: { newVal in
                                viewModel.updatePreferences { $0.noteFilter[idx] = newVal }
                            }
                        )
                    )
                    .disabled(!viewModel.preferences.useNoteFilters)
                    .accessibilityIdentifier("noteFilterToggle_\(idx)")
                }
            }

            Section(header: Text("Octave filter")) {
                ForEach(0..<9, id: \.self) { oct in
                    Toggle(
                        "Octave \(oct)",
                        isOn: Binding(
                            get: { viewModel.preferences.octaveFilter[oct] },
                            set: { newVal in
                                viewModel.updatePreferences { $0.octaveFilter[oct] = newVal }
                            }
                        )
                    )
                    .disabled(!viewModel.preferences.useNoteFilters)
                    .accessibilityIdentifier("octaveFilterToggle_\(oct)")
                }
            }
        }
        .navigationTitle("Note filter")
    }
}

// MARK: - Reference Frequency Wheel Picker (ported from NumberPickerPreference.java)

public struct ReferenceFrequencyPickerView: View {
    @ObservedObject public var viewModel: TunerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var units: Int = 440
    @State private var tenths: Int = 0
    @State private var hundredths: Int = 0

    public init(viewModel: TunerViewModel) {
        self.viewModel = viewModel
        let val = viewModel.preferences.referenceFrequency
        let total = Int((val * 100.0).rounded())
        let u = max(Int(TunerPreferences.minReferenceFrequency), min(Int(TunerPreferences.maxReferenceFrequency), total / 100))
        let rem = max(0, total - u * 100)
        self._units = State(initialValue: u)
        self._tenths = State(initialValue: rem / 10)
        self._hundredths = State(initialValue: rem % 10)
    }

    private var computedValue: Double {
        Double(units) + Double(tenths) / 10.0 + Double(hundredths) / 100.0
    }

    public var body: some View {
        VStack(spacing: 16) {
            Text(String(format: "%.2f Hz", computedValue))
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .padding(.top, 12)
                .accessibilityIdentifier("referenceCurrentValue")

            HStack(spacing: 0) {
                Picker("Units", selection: $units) {
                    ForEach(Int(TunerPreferences.minReferenceFrequency)...Int(TunerPreferences.maxReferenceFrequency), id: \.self) { val in
                        Text("\(val)").tag(val)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: 88)
                .clipped()
                .accessibilityIdentifier("referenceUnitsPicker")

                Text(".")
                    .font(.title.bold())

                Picker("Tenths", selection: $tenths) {
                    ForEach(0...9, id: \.self) { val in
                        Text("\(val)").tag(val)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: 54)
                .clipped()
                .accessibilityIdentifier("referenceTenthsPicker")

                Picker("Hundredths", selection: $hundredths) {
                    ForEach(0...9, id: \.self) { val in
                        Text("\(val)").tag(val)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: 54)
                .clipped()
                .accessibilityIdentifier("referenceHundredthsPicker")

                Text("Hz")
                    .font(.headline)
                    .padding(.leading, 4)
            }

            HStack(spacing: 12) {
                ForEach([415.0, 432.0, 440.0, 442.0, 466.0], id: \.self) { preset in
                    Button(String(format: "%.0f", preset)) {
                        applyPreset(preset)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("referencePreset_\(Int(preset))")
                }
            }
            .padding(.top, 4)

            Spacer()

            Button {
                viewModel.updatePreferences { $0.referenceFrequency = computedValue }
                dismiss()
            } label: {
                Text("ApplyReference")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            .accessibilityIdentifier("referenceApplyButton")
        }
        .navigationTitle("Reference")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func applyPreset(_ value: Double) {
        let total = Int((value * 100.0).rounded())
        units = total / 100
        tenths = (total % 100) / 10
        hundredths = total % 10
    }
}
