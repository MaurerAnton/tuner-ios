<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Tuner Web PWA

Installable offline Progressive Web App (PWA) port of **Tuner** (`billthefarmer/tuner`, `GPL-3.0-only`).

## Features

- Real-time 16,384-point double-precision FFT pitch engine with 16x oversample phase-difference refinement (`< 1 cent` accuracy)
- All **32 built-in historical temperaments** + key rotation + custom `.properties` temperament loading
- Full visual displays on HTML5 Canvas: Scope, Spectrum (zoom + log + yellow maxima lines/cents), Display (Solfa/Bach/Multiple Notes), 4-band Strobe, grand Musical Staff, analog Cents Meter, and VU Signal bar
- 120 Hz Butterworth low-pass filter, downsampling, fundamental filter, note/octave filters, A4 reference calibration (400–500 Hz), transposition (-6..+6), and display lock
- Built-in synthetic tone generator (100–1500 Hz + musical presets) for offline validation in any browser, installable PWA Service Worker cache, and 5 theme modes

## Development & Verification

```bash
cd web
npm ci
npm run typecheck
npm run test -- --run --coverage
npm run build
npm run test:e2e
```

```bash
python3 tools/web_tidy.py --spdx GPL-3.0-only --max-swift-loc 5101 --min-ratio 0.55
```
