<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Tuner Web PWA Parity Matrix

- Upstream Android repo: `billthefarmer/tuner` (`GPL-3.0-only`)
- iOS Swift reference port: `Sources/TunerCore/` + `Sources/TunerApp/` (5,101 source LOC)
- Web PWA implementation: `web/src/core/` + `web/src/ui/`

| Swift / Android Module | Web TypeScript Module | Status |
|---|---|---|
| `FFT.swift` | `web/src/core/fft.ts` | Complete: double-precision radix-2 FFT matching upstream positive-exponent `fftr` with `1/sqrt(N)` scaling |
| `PeakDetect.swift` | `web/src/core/peakDetect.ts` | Complete: adaptive lag/threshold/influence envelope detector |
| `Temperament.swift` | `web/src/core/temperament.ts` | Complete: all **32 historical temperaments** verbatim, A4-anchored `adjustmentRatio`, key rotation, custom `.properties` parser |
| `TunerEngine.swift` | `web/src/core/tunerEngine.ts` | Complete: 16384-point FFT, 1024-step 16x oversample phase-difference refinement, 120 Hz Butterworth low-pass (`G=30.23332184`, `K=0.9338478249`), downsampling `x2..x5`, fundamental/note/octave filters, dynamic octave limit, 24-frame decay, clipboard formatting |
| `TunerSettings.swift` | `web/src/core/tunerSettings.ts` | Complete: all 23 preference fields, 5 theme modes, 4 strobe colour presets, 13 transpose options, 4 input source options, `localStorage` store |
| `TunerViewModel.swift` + `AudioCaptureProvider.swift` | `web/src/core/tunerViewModel.swift` | Complete: live engine + synthetic test tone generator with vibrato/harmonics, lock freeze, custom temperament reloading, clipboard callback |
| `DisplayGeometry.swift` | `web/src/core/displayGeometry.ts` + `web/src/core/tunerGeometry.ts` | Complete: staff note layout/wrapping/highlighted staff glyph transforms (`+scale, -scale` Y-flip), scope zero-crossing sync, fractional log/zoomed spectrum mapping, inertia meter, asymmetric VU signal smoothing |
| `ContentView` / `TunerViewComponents` / `SettingsView` / `HelpView` | `web/src/ui/app.ts` + `web/src/styles.css` | Complete: Canvas Scope, Spectrum with yellow maxima lines & cent labels, Display with Solfa/Bach/multiple notes, 4-band Strobe, grand Staff, analog Cents Meter, VU bar, all single-tap/long-press controls, full Settings & Help modals |
| Analytics & Diagnostics | `web/src/core/tunerDspAnalytics.ts` + `web/src/core/tunerToneUtils.ts` | Complete: note/frequency conversions, temperament deviation tables, pitch stability statistics, strobe speed, 16-bit PCM WAV tone synthesizer |
| PWA App Shell | `web/manifest.webmanifest` + `web/public/sw.js` + icons | Complete: installable offline PWA |
