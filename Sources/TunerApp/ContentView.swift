// SPDX-License-Identifier: GPL-3.0-only
// Main Tuner view with portrait/landscape layouts and faithful touch gestures

import SwiftUI
import TunerCore

public struct ContentView: View {
    @ObservedObject public var viewModel: TunerViewModel
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var showSettings = false
    @State private var showHelp = false
    @State private var showNavigationMenu = false
    @State private var landscapeShowStaff = false

    public init(viewModel: TunerViewModel) {
        self.viewModel = viewModel
    }

    private var activePalette: TunerPalette {
        let mode = ThemeMode(rawValue: viewModel.preferences.theme) ?? .system
        return TunerPalette.palette(for: mode, systemIsDark: systemScheme == .dark)
    }

    public var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let palette = activePalette

            ZStack {
                palette.background.ignoresSafeArea()

                VStack(spacing: 8) {
                    // Custom Action Bar with navigation menu button, temperament banner, and live signal meter
                    topToolbar(palette: palette)
                        .padding(.horizontal, 8)
                        .padding(.top, 4)

                    if isLandscape {
                        landscapeBody(palette: palette)
                    } else {
                        portraitBody(palette: palette)
                    }
                }

                // Top-left navigation popup menu (Settings / Help)
                if showNavigationMenu {
                    VStack {
                        HStack {
                            VStack(alignment: .leading, spacing: 0) {
                                Button {
                                    showNavigationMenu = false
                                    showSettings = true
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "gearshape")
                                        Text("Settings")
                                        Spacer()
                                    }
                                    .font(.body.weight(.medium))
                                    .foregroundColor(palette.toolbarForeground)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("menuSettingsButton")

                                Divider()
                                    .background(Color.white.opacity(0.2))

                                Button {
                                    showNavigationMenu = false
                                    showHelp = true
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "questionmark.circle")
                                        Text("Help")
                                        Spacer()
                                    }
                                    .font(.body.weight(.medium))
                                    .foregroundColor(palette.toolbarForeground)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("menuHelpButton")
                            }
                            .frame(width: 210)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(palette.toolbarBackground)
                                    .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                            )
                            .padding(.leading, 8)
                            .padding(.top, 52)
                            Spacer()
                        }
                        Spacer()
                    }
                    .zIndex(20)
                }

                // Toast overlay (matching Android centered Toast notifications)
                if let toast = viewModel.toastMessage {
                    VStack {
                        Spacer()
                        Text(toast)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(
                                Capsule().fill(Color.black.opacity(0.82))
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                            )
                            .padding(.bottom, 62)
                            .transition(.opacity.combined(with: .scale))
                            .accessibilityIdentifier("toastBanner")
                    }
                    .animation(.easeInOut(duration: 0.2), value: viewModel.toastMessage)
                }

                // Audio error banner if microphone provider reports failure
                if let audioError = viewModel.audioError {
                    VStack {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.yellow)
                            Text(audioError)
                                .font(.caption)
                                .foregroundColor(.white)
                                .lineLimit(3)
                            Spacer()
                            Button("OK") {
                                viewModel.audioError = nil
                            }
                            .font(.caption.bold())
                            .foregroundColor(.cyan)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.88)))
                        .padding(.horizontal, 12)
                        Spacer()
                    }
                    .padding(.top, 52)
                    .accessibilityIdentifier("audioErrorBanner")
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(viewModel: viewModel)
            }
            .sheet(isPresented: $showHelp) {
                HelpView(palette: activePalette)
            }
            .onAppear {
                if !viewModel.isRunning {
                    viewModel.startAudio()
                }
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

    // MARK: - Action Bar

    private func topToolbar(palette: TunerPalette) -> some View {
        HStack(spacing: 10) {
            Button {
                showNavigationMenu.toggle()
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(palette.toolbarForeground)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 8).fill(palette.toolbarBackground))
            }
            .accessibilityIdentifier("navigationMenuButton")

            Text(viewModel.temperamentBannerText())
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier("temperamentBannerText")

            Spacer(minLength: 4)

            // Quick direct buttons so every toggle is accessible both via canvas tap and tap/press
            Button {
                viewModel.toggleFilter()
            } label: {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(viewModel.preferences.filter ? .yellow : palette.toolbarForeground)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.toolbarBackground))
            }
            .accessibilityIdentifier("toolbarFilterButton")

            Button {
                viewModel.toggleZoom()
            } label: {
                Image(systemName: "plus.magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(viewModel.preferences.zoom ? .yellow : palette.toolbarForeground)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.toolbarBackground))
            }
            .accessibilityIdentifier("toolbarZoomButton")

            Button {
                viewModel.toggleLock()
            } label: {
                Image(systemName: viewModel.preferences.lockDisplay ? "lock.fill" : "lock.open")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(viewModel.preferences.lockDisplay ? .yellow : palette.toolbarForeground)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.toolbarBackground))
            }
            .accessibilityIdentifier("toolbarLockButton")

            Button {
                viewModel.toggleStrobeOrStaff()
            } label: {
                Image(systemName: viewModel.preferences.strobeEnabled ? "circle.grid.cross.fill" : "music.note.list")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(viewModel.preferences.strobeEnabled ? .yellow : palette.toolbarForeground)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.toolbarBackground))
            }
            .accessibilityIdentifier("toolbarStrobeStaffButton")

            SignalBarView(signalLevel: viewModel.snapshot.signalLevel)
        }
    }

    // MARK: - Portrait Layout (matching res/layout/main.xml weights)

    private func portraitBody(palette: TunerPalette) -> some View {
        GeometryReader { geo in
            let totalWeight: CGFloat = 0.32 + 0.32 + 1.02 + 0.48 + 0.52
            let available = max(120, geo.size.height - 5 * 8)

            VStack(spacing: 8) {
                // Scope (weight 0.32)
                TunerPanelFrame(palette: palette) {
                    ScopeCanvasView(
                        waveform: viewModel.waveformSamples,
                        filter: viewModel.preferences.filter,
                        fundamentalFilter: viewModel.preferences.fundamentalFilter
                    )
                }
                .frame(height: max(72, available * (0.32 / totalWeight)))
                .contentShape(Rectangle())
                .onTapGesture { viewModel.toggleFilter() }
                .onLongPressGesture(minimumDuration: 0.55) {
                    viewModel.toggleFundamental()
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("scopePanel")

                // Spectrum (weight 0.32)
                TunerPanelFrame(palette: palette) {
                    SpectrumCanvasView(
                        spectrum: viewModel.engineSpectrum,
                        snapshot: viewModel.snapshot,
                        zoom: viewModel.preferences.zoom,
                        downsample: viewModel.preferences.downsample,
                        useNoteFilters: viewModel.preferences.useNoteFilters
                    )
                }
                .frame(height: max(72, available * (0.32 / totalWeight)))
                .contentShape(Rectangle())
                .onTapGesture { viewModel.toggleZoom() }
                .onLongPressGesture(minimumDuration: 0.55) {
                    viewModel.toggleDownsample()
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("spectrumPanel")

                // Display (weight 1.02)
                TunerPanelFrame(palette: palette) {
                    TunerDisplayView(
                        snapshot: viewModel.snapshot,
                        prefs: viewModel.preferences,
                        palette: palette
                    )
                }
                .frame(height: max(108, available * (1.02 / totalWeight)))
                .contentShape(Rectangle())
                .onTapGesture { viewModel.toggleLock() }
                .onLongPressGesture(minimumDuration: 0.55) {
                    viewModel.toggleMultipleNotes()
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("displayPanel")

                // Strobe / Staff (weight 0.48)
                TunerPanelFrame(palette: palette) {
                    if viewModel.preferences.strobeEnabled {
                        StrobeCanvasView(
                            cents: viewModel.snapshot.cents,
                            preset: viewModel.preferences.strobeColourPreset,
                            customForeground: viewModel.preferences.customForegroundARGB,
                            customBackground: viewModel.preferences.customBackgroundARGB,
                            palette: palette
                        )
                    } else {
                        StaffCanvasView(
                            snapshot: viewModel.snapshot,
                            transpose: viewModel.preferences.transpose,
                            palette: palette
                        )
                    }
                }
                .frame(height: max(84, available * (0.48 / totalWeight)))
                .contentShape(Rectangle())
                .onTapGesture { viewModel.toggleStrobeOrStaff() }
                .onLongPressGesture(minimumDuration: 0.55) {
                    viewModel.cycleTheme()
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(viewModel.preferences.strobeEnabled ? "strobePanel" : "staffPanel")

                // Meter (weight 0.52)
                TunerPanelFrame(palette: palette) {
                    MeterCanvasView(
                        cents: viewModel.snapshot.cents,
                        keepScreenOn: viewModel.preferences.keepScreenOn,
                        palette: palette
                    )
                }
                .frame(height: max(84, available * (0.52 / totalWeight)))
                .contentShape(Rectangle())
                .onTapGesture { viewModel.copyResultsToClipboard() }
                .onLongPressGesture(minimumDuration: 0.55) {
                    viewModel.toggleScreen()
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("meterPanel")

                StatusBarView(
                    snapshot: viewModel.snapshot,
                    prefs: viewModel.preferences,
                    palette: palette
                )
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
        }
    }

    // MARK: - Landscape Layout (matching res/layout-land/main.xml)

    private func landscapeBody(palette: TunerPalette) -> some View {
        GeometryReader { geo in
            // Upstream res/layout-land/main.xml weights: 1.02 (display/staff), 0.52 (meter), 0.10 (status)
            let totalWeight: CGFloat = 1.02 + 0.52 + 0.10
            let spacing: CGFloat = 6
            let available = max(120, geo.size.height - spacing * 2 - 4)
            let statusHeight = max(22, available * (0.10 / totalWeight))
            let remaining = max(80, available - statusHeight)
            let displayHeight = remaining * (1.02 / (1.02 + 0.52))
            let meterHeight = remaining * (0.52 / (1.02 + 0.52))

            VStack(spacing: spacing) {
                if landscapeShowStaff {
                    TunerPanelFrame(palette: palette) {
                        StaffCanvasView(
                            snapshot: viewModel.snapshot,
                            transpose: viewModel.preferences.transpose,
                            palette: palette
                        )
                    }
                    .frame(height: displayHeight)
                    .contentShape(Rectangle())
                    .onTapGesture { viewModel.toggleLock() }
                    .onLongPressGesture(minimumDuration: 0.55) { viewModel.cycleTheme() }
                    .accessibilityIdentifier("landscapeStaffPanel")
                } else {
                    TunerPanelFrame(palette: palette) {
                        TunerDisplayView(
                            snapshot: viewModel.snapshot,
                            prefs: viewModel.preferences,
                            palette: palette
                        )
                    }
                    .frame(height: displayHeight)
                    .contentShape(Rectangle())
                    .onTapGesture { viewModel.toggleLock() }
                    .onLongPressGesture(minimumDuration: 0.55) { viewModel.toggleMultipleNotes() }
                    .accessibilityIdentifier("landscapeDisplayPanel")
                }

                TunerPanelFrame(palette: palette) {
                    MeterCanvasView(
                        cents: viewModel.snapshot.cents,
                        keepScreenOn: viewModel.preferences.keepScreenOn,
                        palette: palette
                    )
                }
                .frame(height: meterHeight)
                .contentShape(Rectangle())
                .onTapGesture { landscapeShowStaff.toggle() }
                .onLongPressGesture(minimumDuration: 0.55) { viewModel.toggleScreen() }
                .accessibilityIdentifier("landscapeMeterPanel")

                StatusBarView(
                    snapshot: viewModel.snapshot,
                    prefs: viewModel.preferences,
                    palette: palette
                )
                .frame(height: statusHeight)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
        }
    }
}
