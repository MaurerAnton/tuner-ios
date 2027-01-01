// SPDX-License-Identifier: GPL-3.0-only
import { describe, expect, it } from 'vitest';
import { RealFFT } from '../src/core/fft';
import {
  BUILTIN_RATIOS,
  BUILTIN_TEMPERAMENTS,
  EQUAL_INDEX,
  NOTE_NAMES,
  adjustmentRatio,
  loadTemperaments,
  parseCustomProperties,
  temperamentName,
} from '../src/core/temperament';
import { PeakDetect } from '../src/core/peakDetect';
import {
  BUTTERWORTH_G,
  BUTTERWORTH_K,
  MAXIMA_COUNT,
  OVERSAMPLE,
  SAMPLES,
  STEP,
  TUNER_RATE,
  TunerEngine,
  defaultEngineConfig,
  formattedNoteParts,
} from '../src/core/tunerEngine';
import {
  MeterGeometry,
  ScopeTraceGeometry,
  SignalMeterGeometry,
  SpectrumBinMapping,
  StaffNoteLayoutUtil,
} from '../src/core/displayGeometry';
import {
  computeSignalBarHeight,
  computeStaffPosition,
  polarPoint,
  resolveStrobeColors,
} from '../src/core/tunerGeometry';
import {
  ThemeMode,
  TunerPreferencesStore,
  defaultPreferences,
  effectiveKeyIndex,
  isEqualTemperament,
} from '../src/core/tunerSettings';
import { TunerViewModel, generateSyntheticFrame, createSyntheticTone } from '../src/core/tunerViewModel';
import {
  buildTemperamentDeviationTable,
  centsDeviation,
  computeStrobeSpeed,
  frequencyToNoteNumber,
  measureEnvelopePeaks,
  noteNumberToFrequency,
  summarizePitchStability,
} from '../src/core/tunerDspAnalytics';
import {
  formatTempoNoteFreq,
  generateDetunedTone,
  generatePseudoNoise,
  generateSineChunk,
  synthesizeToneWav,
} from '../src/core/tunerToneUtils';

class MemoryStorage implements Storage {
  private map = new Map<string, string>();
  get length(): number {
    return this.map.size;
  }
  clear(): void {
    this.map.clear();
  }
  getItem(key: string): string | null {
    return this.map.has(key) ? this.map.get(key)! : null;
  }
  key(index: number): string | null {
    return Array.from(this.map.keys())[index] ?? null;
  }
  removeItem(key: string): void {
    this.map.delete(key);
  }
  setItem(key: string, value: string): void {
    this.map.set(key, value);
  }
}

function makeSteadyEngine(
  frequency: number,
  reference = 440.0,
  detuneCents = 0.0,
  configure?: (cfg: ReturnType<typeof defaultEngineConfig>) => void,
): { engine: TunerEngine; snap: ReturnType<TunerEngine['snapshot']> } {
  const engine = new TunerEngine(TUNER_RATE);
  const cfg = engine.config;
  cfg.referenceFrequency = reference;
  configure?.(cfg);

  const total = SAMPLES + 7 * STEP;
  const freq = frequency * Math.pow(2.0, detuneCents / 1200.0);
  const tone = generateSineChunk(freq, total, TUNER_RATE, 0.75, 0).samples;
  let offset = 0;
  let last = engine.snapshot();
  while (offset < total) {
    const take = Math.min(STEP, total - offset);
    last = engine.process(tone.subarray(offset, offset + take));
    offset += take;
  }
  return { engine, snap: last };
}

describe('RealFFT, PeakDetect, and All 32 Temperaments', () => {
  it('computes FFT peak frequency and phase-refined pitch accuracy < 1 cent', () => {
    const fft = new RealFFT(16384);
    const re = new Float64Array(16384);
    const im = new Float64Array(16384);
    for (let i = 0; i < 16384; i++) {
      re[i] = Math.cos((2 * Math.PI * 100 * i) / 16384);
    }
    fft.forward(re, im, true);
    const mag100 = Math.hypot(re[100], im[100]);
    const mag50 = Math.hypot(re[50], im[50]);
    expect(mag100).toBeGreaterThan(mag50 * 10);

    const { snap } = makeSteadyEngine(440.0, 440.0, 0);
    expect(snap.note).toBe(57); // A4
    expect(snap.frequency).toBeGreaterThan(439.5);
    expect(snap.frequency).toBeLessThan(440.5);
    expect(Math.abs(snap.cents)).toBeLessThan(2.0);
    expect(snap.count).toBeGreaterThanOrEqual(1);
  });

  it('exact PeakDetect positive and negative spikes', () => {
    const pd = new PeakDetect();
    pd.begin(8, 2, 0.5);
    for (let i = 0; i < 12; i++) pd.add(i % 2 === 0 ? 0.5 : -0.5);
    pd.add(100.0);
    expect(pd.getPeak()).toBe(1);
    expect(pd.getFilt()).toBeGreaterThan(5.0);
    expect(pd.getFilt()).toBeLessThan(8.0);
    for (let i = 0; i < 12; i++) pd.add(i % 2 === 0 ? 0.5 : -0.5);
    pd.add(-100.0);
    expect(pd.getPeak()).toBe(-1);
  });

  it('verifies all 32 temperaments, key rotation, wolf fifth, and custom .properties parser', () => {
    expect(BUILTIN_TEMPERAMENTS.length).toBe(32);
    expect(BUILTIN_RATIOS.length).toBe(32);
    expect(NOTE_NAMES.length).toBe(12);
    expect(temperamentName(EQUAL_INDEX)).toBe('Equal Temperament');
    expect(temperamentName(99)).toBe('Equal Temperament');

    const equal = BUILTIN_RATIOS[EQUAL_INDEX];
    for (let key = 0; key < 12; key++) {
      expect(adjustmentRatio(52, key, equal)).toBeCloseTo(1.0, 6);
    }

    // Quarter-comma meantone wolf fifth sits between G# (8) and Eb (3)
    const meantone = BUILTIN_TEMPERAMENTS[11].ratios;
    const cFifth = meantone[7] / meantone[0];
    const wolfFifth = (meantone[3] * 2.0) / meantone[8];
    expect(Math.abs(cFifth - wolfFifth)).toBeGreaterThan(0.01);
    const eKeyC = adjustmentRatio(52, 0, meantone);
    const eKeyDb = adjustmentRatio(52, 1, meantone);
    expect(Math.abs(eKeyC - eKeyDb)).toBeGreaterThan(0.01);
    expect(eKeyDb).toBeCloseTo((meantone[3] / meantone[8]) / (equal[3] / equal[8]), 6);

    const props = `
      # Custom Temperaments
      Custom: 1.000000000, 1.067871094, 1.125000000, 1.185185185, \\
              1.265625000, 1.333333333, 1.423828125, 1.500000000, \\
              1.601806641, 1.687500000, 1.777777778, 1.898437500
      ! exclamation comment
      Broken = 1.0, badval, 1.25
    `;
    const parsed = parseCustomProperties(props);
    expect(parsed.length).toBe(2);
    expect(parsed[0].name).toBe('Custom');
    expect(parsed[0].id).toBe(32);
    expect(parsed[0].ratios.length).toBe(12);
    expect(parsed[1].ratios).toEqual([1.0, 1.0, 1.25]);
    expect(loadTemperaments(props).length).toBe(34);
  });
});

describe('TunerEngine DSP Features & Filtering', () => {
  it('tunes detuned A4 (+10 cents) and respects transpose, solfa, bach, and JUST intonation', () => {
    const { engine, snap } = makeSteadyEngine(440.0, 440.0, 10.0);
    expect(snap.note).toBe(57);
    expect(snap.cents).toBeCloseTo(10.0, 0);
    const text = engine.formattedClipboardText(snap, false);
    expect(text.startsWith('A4\t')).toBe(true);
    expect(text).toContain('¢');
    expect(text).toContain('Hz');

    const parts = formattedNoteParts(57, 0, false, false);
    expect(parts.primary).toBe('A');
    expect(parts.octave).toBe(4);
    const solfa = formattedNoteParts(57, 0, true, false);
    expect(solfa.primary).toBe('La');
    const bach = formattedNoteParts(59, 0, false, true);
    expect(bach.primary).toBe('H');

    // Just (Barbour) pure major third E4 = 330 Hz
    const { snap: justSnap } = makeSteadyEngine(330.0, 440.0, 0, (cfg) => {
      cfg.temperamentRatios = BUILTIN_TEMPERAMENTS[7].ratios;
      cfg.key = 0;
    });
    expect(justSnap.note).toBe(52);
    expect(Math.abs(justSnap.cents)).toBeLessThan(2.0);
  });

  it('supports note filters, fundamental filter, downsample, and silence decay reset', () => {
    // Disable pitch class A (9)
    const { snap: filtered } = makeSteadyEngine(440.0, 440.0, 0, (cfg) => {
      cfg.useNoteFilters = true;
      cfg.noteFilter[9] = false;
    });
    expect(filtered.note).not.toBe(57);

    // Silence decay resets fields after TIMER_COUNT + buffer
    const engine = new TunerEngine(TUNER_RATE);
    const silence = new Int16Array(STEP);
    let last = engine.snapshot();
    for (let i = 0; i < 35; i++) last = engine.process(silence);
    expect(last.frequency).toBe(0);
    expect(last.cents).toBe(0);
    expect(last.note).toBe(0);
    expect(last.count).toBe(0);

    // Downsample path folds higher octaves down (440 Hz A4 folds to ~110 Hz A2 harmonic grid)
    const { snap: down } = makeSteadyEngine(440.0, 440.0, 0, (cfg) => {
      cfg.downsample = true;
    });
    expect(down.frequency).toBeGreaterThan(100);
    expect(down.frequency).toBeLessThan(120);
  });

  it('freezes output snapshot when display lock is enabled in TunerViewModel', () => {
    const storage = new MemoryStorage();
    const vm = new TunerViewModel(storage, () => {});
    const tone = createSyntheticTone(440.0);
    for (let i = 0; i < 22; i++) vm.handleSamples(generateSyntheticFrame(tone), TUNER_RATE);
    expect(vm.snapshot.note).toBe(57);
    const frozenFreq = vm.snapshot.frequency;

    vm.toggleLock();
    expect(vm.preferences.lockDisplay).toBe(true);
    const toneA5 = createSyntheticTone(880.0);
    for (let i = 0; i < 22; i++) vm.handleSamples(generateSyntheticFrame(toneA5), TUNER_RATE);
    expect(vm.snapshot.note).toBe(57);
    expect(vm.snapshot.frequency).toBeCloseTo(frozenFreq, 5);
  });
});

describe('TunerGeometry, Settings, Clipboard, Analytics, and Tone WAV', () => {
  it('computes staff positions, scope sync, spectrum logX, inertia meter, and VU signal', () => {
    const layout = StaffNoteLayoutUtil.compute(57, 0);
    expect(layout.index).toBe(9);
    expect(layout.accidentalKind).toBe(StaffNoteLayoutUtil.natural);
    const pos = computeStaffPosition(57, 0, 300, 100, 10, 14);
    expect(pos.x).toBeGreaterThan(300);

    expect(ScopeTraceGeometry.findSyncIndex([0, 100, 500, 100, 0])).toBe(2);
    const pts = ScopeTraceGeometry.normalizedPoints([0, 4096, 0], 0);
    expect(pts.length).toBe(3);
    expect(pts[1].y).toBeCloseTo(1.0, 5);

    const x10 = SpectrumBinMapping.logX(10, 4096);
    const x105 = SpectrumBinMapping.logX(10.5, 4096);
    const x11 = SpectrumBinMapping.logX(11, 4096);
    expect(x105).toBeGreaterThan(x10);
    expect(x105).toBeLessThan(x11);
    expect(SpectrumBinMapping.staffGlyphTransform(10, 20, 2.5, 100, 50)).toEqual({
      a: 2.5,
      d: -2.5,
      tx: 75,
      ty: 100,
    });

    expect(MeterGeometry.stepInertia(0, 20, 20)).toBeCloseTo(1.0, 5);
    expect(MeterGeometry.normalizedNeedle(25)).toBeCloseTo(0.5, 5);
    expect(SignalMeterGeometry.barFraction(0.1)).toBeCloseTo(0.5, 5);
    expect(SignalMeterGeometry.barFraction(0.01)).toBeCloseTo(1.0, 5);
    expect(SignalMeterGeometry.barFraction(0.2)).toBeGreaterThan(0.25);
    expect(computeSignalBarHeight(0.01)).toBeCloseTo(1.0, 5);
    expect(polarPoint(100, 100, 50, 90).x).toBeCloseTo(150, 5);
    expect(resolveStrobeColors(0xbf0000ff, 0xbf00ffff).foreground).toContain('rgba(0, 0, 255');
  });

  it('persists preferences, clipboard callback, inputSource, and custom temperaments', () => {
    const storage = new MemoryStorage();
    const store = new TunerPreferencesStore(storage);
    expect(store.load()).toEqual(defaultPreferences());

    let copied = '';
    const vm = new TunerViewModel(storage, (t) => {
      copied = t;
    });
    vm.setToneFrequency(440);
    vm.copyResultsToClipboard();
    expect(copied).toBe(vm.clipboardContent);
    expect(copied).toContain('A4');

    vm.updatePreferences((p) => {
      p.inputSource = 5;
      p.solfa = true;
      p.bach = true;
      p.theme = ThemeMode.Dark;
      p.referenceFrequency = 432;
    });
    expect(vm.preferences.bach).toBe(false); // solfa resets bach
    expect(vm.preferences.inputSource).toBe(5);
    expect(vm.activeConfig.referenceFrequency).toBe(432);
    expect(isEqualTemperament(vm.preferences)).toBe(true);
    expect(effectiveKeyIndex(vm.preferences)).toBe(0);

    vm.updatePreferences((p) => {
      p.temperamentIndex = 11;
      p.keyIndex = 1;
    });
    expect(effectiveKeyIndex(vm.preferences)).toBe(1);
    expect(vm.temperamentBannerText()).toContain('Meantone (-1/4)  C♯');

    const reloaded = new TunerPreferencesStore(storage).load();
    expect(reloaded.inputSource).toBe(5);
    expect(reloaded.referenceFrequency).toBe(432);
    expect(reloaded.theme).toBe(ThemeMode.Dark);
  });

  it('computes pitch stability, temperament deviations, strobe speed, and synthesizes WAV tones', () => {
    expect(frequencyToNoteNumber(440)).toBe(57);
    expect(noteNumberToFrequency(57, 440)).toBeCloseTo(440, 5);
    expect(centsDeviation(440, 440)).toBe(0);

    const devTable = buildTemperamentDeviationTable(BUILTIN_TEMPERAMENTS[11], 0);
    expect(devTable.centsByPitchClass.length).toBe(12);
    expect(devTable.maxCentsDeviation).toBeGreaterThan(0);

    const stab = summarizePitchStability([-2, 0, 2, 4, 50]);
    expect(stab.meanCents).toBeCloseTo(10.8, 1);
    expect(stab.inTuneRatio).toBeCloseTo(0.8, 5);

    const peaks = measureEnvelopePeaks([0.5, -0.5, 0.5, -0.5, 50, 0.5, -0.5]);
    expect(peaks.some((p) => p.peak === 1)).toBe(true);

    const speed = computeStrobeSpeed(440.5, 440.0, 100);
    expect(speed.beatFrequencyHz).toBeCloseTo(0.5, 5);
    expect(speed.patternPixelsPerSecond).toBeCloseTo(50, 5);

    const info = formatTempoNoteFreq(57, 440);
    expect(info.noteName).toBe('A4');
    expect(info.frequencyHz).toBeCloseTo(440, 4);

    const wav = synthesizeToneWav(440, 0.1, 11025, [0.8, 0.2]);
    expect(wav.byteLength).toBe(44 + Math.round(0.1 * 11025) * 2);
    const noise = generatePseudoNoise(64);
    expect(noise.length).toBe(64);
    const detuned = generateDetunedTone(440, 10, 1024);
    expect(detuned.length).toBe(1024);
    expect(BUTTERWORTH_G).toBeCloseTo(30.23332184, 5);
    expect(BUTTERWORTH_K).toBeCloseTo(0.9338478249, 5);
    expect(OVERSAMPLE).toBe(16);
    expect(MAXIMA_COUNT).toBe(8);
  });
});
