// SPDX-License-Identifier: GPL-3.0-only
// Tuner iOS application entry point

import SwiftUI
import UIKit
import TunerCore

@main
struct TunerApp: App {
    @StateObject private var viewModel: TunerViewModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let args = ProcessInfo.processInfo.arguments
        let pasteboardWriter: (String) -> Void = { text in
            UIPasteboard.general.string = text
        }
        if args.contains("-UITestMode") {
            let provider = SyntheticAudioCaptureProvider(frequency: 440.0, frameIntervalMilliseconds: 120)
            _viewModel = StateObject(wrappedValue: TunerViewModel(
                captureProvider: provider,
                isUITestMode: true,
                copyToClipboard: pasteboardWriter
            ))
        } else {
            _viewModel = StateObject(wrappedValue: TunerViewModel(
                captureProvider: LiveAudioCaptureProvider(),
                isUITestMode: false,
                copyToClipboard: pasteboardWriter
            ))
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
                .onChange(of: viewModel.screenShouldStayAwake) { newValue in
                    UIApplication.shared.isIdleTimerDisabled = newValue
                }
                .onChange(of: scenePhase) { phase in
                    switch phase {
                    case .active:
                        if !viewModel.isRunning {
                            viewModel.startAudio()
                        }
                    case .background, .inactive:
                        viewModel.savePreferences()
                        viewModel.stopAudio()
                    @unknown default:
                        break
                    }
                }
        }
    }
}
