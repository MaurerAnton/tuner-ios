<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Parity Matrix — Tuner iOS vs `billthefarmer/tuner`

Upstream repository: `https://github.com/billthefarmer/tuner`  
Upstream commit: `bb3848e`  
Upstream license: `GPL-3.0-only` (GNU General Public License v3.0 or later)  
Target license: `GPL-3.0-only`

## 1. Core Java Classes -> Swift Counterparts

| Upstream Java Class | Lines | Swift Counterpart | Module | Parity Notes |
|---|---:|---|---|---|
| `Tuner.java` (main activity + `Audio` DSP inner class + `Complex` + `Maxima`) | 1872 | `TunerEngine.swift`, `TunerSettings.swift`, `TunerViewModel.swift`, `ContentView.swift` | `TunerCore` + `TunerApp` | Full 16384-point FFT, 1024-sample step, phase-difference refinement (`expect`, `qpd`, `xf`), Butterworth 120 Hz low-pass filter (`G=30.23332184`, `K=0.9338478249`), RMS signal level, downsampling (`x2..x5`), fundamental filter, note/octave filters, display lock, 24-frame decay timer, 8 maxima tracking, clipboard formatting (`%s%s%d\t%+5.2f¢\t%4.2fHz\t%4.2fHz\t%+5.2fHz\n`) |
| `PeakDetect.java` | 156 | `PeakDetect.swift` | `TunerCore` | Exact port of lag=32, threshold=2, influence=0.5, epsilon=0.01, 16383 wraparound, rolling average/stddev |
| `Settings.java` | 211 | `SettingsView.swift` (`fileImporter`) | `TunerApp` | Custom temperament `.properties` import and storage |
| `SettingsFragment.java` | 359 | `SettingsView.swift`, `NoteFiltersView`, `ReferenceFrequencyPickerView` | `TunerApp` | All preferences, dependencies (solfa resets bach, equal temperament disables key and resets to 0), custom temperament loading, icons/summaries |
| `Display.java` | 357 | `TunerViewComponents.swift` (`TunerDisplayView`), `DisplayGeometry.swift` | `TunerApp` + `TunerCore` | Single note view (solfa/bach/standard, accidental, octave, cents, nearest Hz, frequency Hz, reference Hz, difference Hz), lock icon, and up-to-8 multiple notes table |
| `Spectrum.java` | 308 | `TunerViewComponents.swift` (`SpectrumCanvasView`), `DisplayGeometry.swift` | `TunerApp` + `TunerCore` | Graticule grid, log-scale spectrum trace, zoomed spectrum around current note, yellow maxima frequency markers, `D` (downsample) and `NF` (note filter) badges |
| `Scope.java` | 138 | `TunerViewComponents.swift` (`ScopeCanvasView`), `DisplayGeometry.swift` | `TunerApp` + `TunerCore` | Zero-crossing sync (`maxdx`/`dx`), auto-normalized waveform trace, `F` and `FF` badges |
| `Graticule.java` | 126 | `TunerViewComponents.swift` (`GraticuleView`) | `TunerApp` | Black panel with dark green grid lines (`0xff007f00`) |
| `Strobe.java` | 316 | `TunerViewComponents.swift` (`StrobeCanvasView`), `TunerPalette.swift`, `DisplayGeometry.swift` | `TunerApp` + `TunerCore` | Four octave strobe bands (1x, 2x, 4x, 8x blocks), 20/30/40 cents blur thresholds, inertia smoothing `/20`, blue/olive/magenta/custom presets |
| `Staff.java` | 415 | `TunerViewComponents.swift` (`StaffCanvasView`), `DisplayGeometry.swift` | `TunerApp` + `TunerCore` | Exact Treble Clef, Bass Clef, Note Head, Sharp, Flat Bezier control-point tables, grand staff lines, ledger lines, octave wrapping logic |
| `Meter.java` | 230 | `TunerViewComponents.swift` (`MeterCanvasView`), `DisplayGeometry.swift` | `TunerApp` + `TunerCore` | ±50 cents scale with major ticks (0..50 in steps of 10) and minor ticks (every 2 cents), inertia smoothing, thumb indicator, keep-screen-on icon |
| `SignalView.java` | 160 | `TunerViewComponents.swift` (`SignalBarView`), `DisplayGeometry.swift` | `TunerApp` + `TunerCore` | VU meter with asymmetric attack/release (`/5` vs `/10`), logarithmic scale `log(0.01)`, red/yellow/green gradient |
| `Status.java` | 212 | `TunerViewComponents.swift` (`StatusBarView`) | `TunerApp` | Sample rate plus active flags (`Transpose`, `filter`, `fund`, `note`, `down`, `zoom`, `lock`, `mult`, `screen`, `strobe`) |
| `TunerView.java` | 110 | `TunerPanelFrame` | `TunerApp` | Rounded border framing and panel inset |
| `Help.java` | 133 | `HelpView.swift`, `HelpContent.swift` | `TunerApp` + `TunerCore` | Full `res/raw/help.html` content rendered natively |
| `AboutPreference.java` | 105 | `HelpView.swift` (`AboutView`), `AboutInfo` | `TunerApp` + `TunerCore` | Version, copyright, upstream attribution, GPLv3 licence screen |
| `NumberPickerPreference.java` | 182 | `ReferenceFrequencyPickerView` | `TunerApp` | 3-wheel `Units . Tenths Hundredths Hz` picker, 400–500 Hz range, presets |
| `ColourPicker.java` | 186 | `ColourPickerView.swift` (`HSVColourWheel`) | `TunerApp` | Sweep gradient outer ring and centre colour swatch |
| `ColourPickerPreference.java` | 155 | `StrobeColourPickerSheet` | `TunerApp` | Live strobe preview with foreground/background HSV wheels |
| `PreferenceView.java` | 56 | `HSVColourWheel` | `TunerApp` | Fixed-aspect colour wheel sizing |
| `StrobeView.java` | 227 | `StrobeCanvasView` | `TunerApp` | Reused live strobe preview for custom colour dialog |
| Android `AudioRecord` | — | `AudioCaptureProvider.swift`, `LiveAudioCaptureProvider.swift`, `AudioCaptureProvider` | `TunerCore` + `TunerApp` | `AVAudioEngine` mic tap at 11025 Hz mono Int16 via `AVAudioConverter`, with deterministic `SyntheticAudioCaptureProvider` for Simulator/UI tests |

## 2. All 32 Historical Temperaments (Exact Verbatim Tables)

All 32 built-in temperaments are preserved verbatim in `Sources/TunerCore/Temperament.swift`:
0. Kirnberger II
1. Kirnberger III
2. Werckmeister III
3. Werckmeister IV
4. Werckmeister V
5. Werckmeister VI
6. Bach (Klais)
7. Just (Barbour)
8. Equal Temperament (default)
9. Pythagorean
10. Van Zwolle
11. Meantone (-1/4)
12. Silbermann (-1/6)
13. Salinas (-1/3)
14. Zarlino (-2/7)
15. Rossi (-1/5)
16. Rossi (-2/9)
17. Rameau (-1/4)
18. Kellner
19. Vallotti
20. Young II
21. Bendeler III
22. Neidhardt I
23. Neidhardt II
24. Neidhardt III
25. Bruder 1829
26. Barnes 1977
27. Lambert 1774
28. Schlick (H. Vogel)
29. Meantone # (-1/4)
30. Meantone b (-1/4)
31. Lehman-Bach

Plus Java `.properties`-format custom temperament parsing with line continuations, comments, alphabetical ordering, and fallback to `1.0` for malformed values.

## 3. All Preferences Ported (`res/xml/preferences.xml`)

| Preference Key | Swift Property (`TunerPreferences`) | Default | UI Location |
|---|---|---|---|
| `pref_input` | `inputSource` | `0` | Settings -> Input |
| `pref_filter` | `filter` | `false` | Settings -> Input & Scope tap & Toolbar |
| `pref_down` | `downsample` | `false` | Settings -> Input & Spectrum long-press |
| `pref_screen` | `keepScreenOn` | `false` | Settings -> Display & Meter long-press |
| `pref_zoom` | `zoom` | `true` | Settings -> Display & Spectrum tap & Toolbar |
| `pref_solfa` | `solfa` | `false` | Settings -> Display |
| `pref_bach` | `bach` | `false` | Settings -> Display (disabled when solfa on) |
| `pref_mult` | `multipleNotes` | `false` | Settings -> Display & Display long-press |
| `pref_fund` | `fundamentalFilter` | `false` | Settings -> Note filter & Scope long-press |
| `pref_filters` | `useNoteFilters` | `false` | Settings -> Note filter |
| `pref_note` | `noteFilter[12]` | all `true` | Settings -> Note filter |
| `pref_octave` | `octaveFilter[9]` | all `true` | Settings -> Note filter |
| `pref_strobe` | `strobeEnabled` | `false` | Settings -> Strobe & Strobe/Staff tap & Toolbar |
| `pref_colour` | `strobeColourPreset` | `0` | Settings -> Strobe |
| `pref_custom` | `customForegroundARGB` / `customBackgroundARGB` | `0xbfff0000` / `0xbf0000ff` | Settings -> Strobe -> Custom sheet |
| `pref_refer` | `referenceFrequency` | `440.0` | Settings -> Reference (400–500 Hz wheel) |
| `pref_transpose` | `transpose` | `0` | Settings -> Reference (-6..+6) |
| `pref_temper` | `temperamentIndex` | `8` | Settings -> Temperament |
| `pref_key` | `keyIndex` | `0` | Settings -> Temperament |
| `pref_theme` | `theme` | `2` (System; also supports Light/Dark/White/Black) | Settings -> Theme |
| `pref_props` | `customTemperamentsProps` | `""` | Settings -> Temperament -> Load custom |

## 4. Gesture & Interaction Parity

| Upstream Target | Single Tap / Click | Long Press |
|---|---|---|
| Scope | Toggle audio filter (`pref_filter`) | Toggle fundamental filter (`pref_fund`) |
| Spectrum | Toggle spectrum zoom (`pref_zoom`) | Toggle downsampling (`pref_down`) |
| Display | Toggle display lock (`lockDisplay`) | Toggle multiple notes (`pref_mult`) |
| Strobe / Staff (portrait) | Toggle strobe vs staff | Cycle theme Light -> Dark -> System -> White -> Black |
| Meter (portrait) | Copy results to clipboard | Toggle keep screen on (`pref_screen`) |
| Staff / Display (landscape) | Toggle lock | Cycle theme / multiple notes |
| Meter (landscape) | Switch display vs staff | Toggle keep screen on |
