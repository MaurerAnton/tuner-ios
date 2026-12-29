<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Tuner iOS

A native Swift + SwiftUI + AVFoundation + Accelerate vDSP iOS port of **Tuner** by [Bill Farmer](https://github.com/billthefarmer/tuner), a precision multi-temperament chromatic instrument and accordion tuner.

## Key Features

- **Real-time FFT Pitch Engine (`TunerCore`)**: Accelerate `vDSP_DFT` 16384-point FFT with 16x oversample phase-difference frequency refinement (`< 1 cent` accuracy across A1–A5).
- **32 Historical Temperaments + Custom Loading**: Exact verbatim ratio tables from Kirnberger II/III, Werckmeister III–VI, Bach (Klais), Just (Barbour), Equal, Pythagorean, Van Zwolle, Meantone, Silbermann, Salinas, Zarlino, Rossi, Rameau, Kellner, Vallotti, Young II, Bendeler III, Neidhardt I–III, Bruder 1829, Barnes 1977, Lambert 1774, Schlick, and Lehman-Bach, plus `.properties` custom temperament file import.
- **Complete Visual Displays (SwiftUI Canvas)**:
  - **Scope**: Zero-crossing synchronized PCM waveform.
  - **Spectrum**: Logarithmic and note-zoomed FFT spectrum with maxima markers.
  - **Display**: Large note name, accidental, octave, cents deviation, nearest/frequency/reference/difference Hz, lock indicator, and up to 8 simultaneous notes.
  - **Strobe**: Four-octave classic rotating strobe bands with inertia smoothing, blur thresholds, and built-in/custom colour pickers.
  - **Staff**: Grand treble+bass staff with exact original Bezier paths for clefs, notes, sharps, and flats.
  - **Meter**: Smooth analog needle meter (-50¢ to +50¢).
  - **Status Bar & Toolbar Signal Level Meter**: Sample rate, active filter flags, and VU signal bar.
- **DSP Controls**: 120 Hz Butterworth low-pass filter, fundamental filter, note & octave filters, downsampling mode, display lock, A4 reference calibration (400–500 Hz), transposition (-6 to +6), Solfège and Bach note naming.
- **Themes**: Light, Dark, System, White, Black.
- **Help, About & GPLv3 Licence**: Native Help guide and About/Licence views.

## Building & Testing

Requires Xcode 16+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
xcodegen generate
xcodebuild test -project Tuner.xcodeproj -scheme Tuner -destination "platform=iOS Simulator,name=iPhone 16" CODE_SIGNING_ALLOWED=NO
```

Repository hygiene and LOC parity check:

```bash
python3 tools/tidy.py --spdx GPL-3.0-only --upstream-loc 6014 --min-ratio 0.65
```

## License

GNU General Public License v3.0 only (`GPL-3.0-only`). See [LICENSE](LICENSE) and [NOTICE](NOTICE) for full attribution to Bill Farmer and upstream commit `bb3848e`.
