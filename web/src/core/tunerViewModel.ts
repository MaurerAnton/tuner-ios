// SPDX-License-Identifier: GPL-3.0-only
// tunerViewModel.ts - Full TunerViewModel + synthetic tone generator ported from TunerViewModel.swift & AudioCaptureProvider.swift

import {
  DEFAULT_TEMPER,
  Temperament,
  loadTemperaments,
} from './temperament';
import {
  MAX_REFERENCE_FREQUENCY,
  MIN_REFERENCE_FREQUENCY,
  THEME_MODE_NAMES,
  TunerPreferences,
  TunerPreferencesStore,
  effectiveKeyIndex,
} from './tunerSettings';
import {
  OVERSAMPLE,
  SAMPLES,
  STEP,
  TUNER_RATE,
  TunerEngine,
  TunerEngineConfig,
  TunerSnapshot,
  defaultEngineConfig,
  formattedNoteParts,
  makeEmptySnapshot,
} from './tunerEngine';

export interface SyntheticToneGenerator {
  frequency: number;
  amplitude: number;
  harmonicMix: number[];
  sampleRate: number;
  phase: number;
  frameIndex: number;
}

export function createSyntheticTone(frequency = 440.0): SyntheticToneGenerator {
  return {
    frequency,
    amplitude: 0.55,
    harmonicMix: [0.72, 0.16, 0.08, 0.04],
    sampleRate: TUNER_RATE,
    phase: 0,
    frameIndex: 0,
  };
}

export function generateSyntheticFrame(tone: SyntheticToneGenerator): Int16Array {
  const count = STEP;
  const sr = tone.sampleRate;
  const vibratoCents = Math.sin(tone.frameIndex * 0.25) * 1.5;
  const currentFreq = tone.frequency * Math.pow(2.0, vibratoCents / 1200.0);
  const phaseStep = (2.0 * Math.PI * currentFreq) / sr;
  tone.frameIndex += 1;

  const chunk = new Int16Array(count);
  let phase = tone.phase;
  for (let i = 0; i < count; i++) {
    let sum = 0.0;
    for (let hIdx = 0; hIdx < tone.harmonicMix.length; hIdx++) {
      const h = hIdx + 1;
      sum += tone.harmonicMix[hIdx] * Math.sin(phase * h);
    }
    const clamped = Math.max(-0.95, Math.min(0.95, sum * tone.amplitude));
    chunk[i] = Math.round(clamped * 32767.0);
    phase += phaseStep;
  }
  tone.phase = phase % (2.0 * Math.PI);
  return chunk;
}

export class TunerViewModel {
  preferences: TunerPreferences;
  snapshot: TunerSnapshot = makeEmptySnapshot();
  waveformSamples: number[] = new Array<number>(STEP).fill(0);
  isRunning = false;
  audioError: string | null = null;
  toastMessage: string | null = null;
  screenShouldStayAwake = false;
  clipboardContent = '';
  temperaments: Temperament[];
  tone: SyntheticToneGenerator = createSyntheticTone(440.0);
  copyToClipboard: (text: string) => void;

  private readonly engine = new TunerEngine();
  private readonly store: TunerPreferencesStore;
  private timerId: number | null = null;

  constructor(
    storage: Storage,
    copyToClipboard?: (text: string) => void,
  ) {
    this.store = new TunerPreferencesStore(storage);
    this.preferences = this.store.load();
    this.temperaments = loadTemperaments(this.preferences.customTemperamentsProps);
    this.screenShouldStayAwake = this.preferences.keepScreenOn;
    this.copyToClipboard =
      copyToClipboard ?? ((text) => void navigator.clipboard?.writeText(text).catch(() => {}));
    this.syncEngineConfig();
  }

  get spectrum(): Float64Array {
    return this.engine.xa;
  }

  get activeConfig(): TunerEngineConfig {
    return this.engine.config;
  }

  setToneFrequency(freq: number): void {
    this.tone = createSyntheticTone(freq);
    this.tone.frameIndex = 0;
    this.tone.phase = 0;
    if (!this.isRunning) {
      for (let i = 0; i < 22; i++) {
        this.handleSamples(generateSyntheticFrame(this.tone), TUNER_RATE);
      }
    }
  }

  startSynthetic(): void {
    if (this.isRunning) return;
    this.syncEngineConfig();
    this.tone.frameIndex = 0;
    this.tone.phase = 0;
    for (let i = 0; i < 22; i++) {
      this.handleSamples(generateSyntheticFrame(this.tone), TUNER_RATE);
    }
    this.isRunning = true;
    this.audioError = null;
    this.timerId = window.setInterval(() => {
      if (!this.isRunning) return;
      this.handleSamples(generateSyntheticFrame(this.tone), TUNER_RATE);
    }, 90);
  }

  stop(): void {
    if (this.timerId !== null) {
      window.clearInterval(this.timerId);
      this.timerId = null;
    }
    this.isRunning = false;
  }

  handleSamples(samples: Int16Array, sampleRate: number): void {
    if (this.engine.sampleRate !== sampleRate) {
      this.engine.updateSampleRate(sampleRate);
    }
    const next = this.engine.process(samples);
    if (!this.preferences.lockDisplay) {
      this.snapshot = next;
      const short = new Array<number>(STEP);
      for (let i = 0; i < STEP; i++) short[i] = this.engine.data[i];
      this.waveformSamples = short;
    }
  }

  syncEngineConfig(): void {
    const activeKey = effectiveKeyIndex(this.preferences);
    const idx = this.preferences.temperamentIndex;
    const rawRatios =
      idx >= 0 && idx < this.temperaments.length
        ? this.temperaments[idx].ratios
        : this.engine.config.temperamentRatios;
    const ratios =
      rawRatios.length >= 12
        ? rawRatios.slice(0, 12)
        : defaultEngineConfig().temperamentRatios;

    const cfg: TunerEngineConfig = {
      referenceFrequency: this.preferences.referenceFrequency,
      temperamentRatios: ratios,
      key: activeKey,
      transpose: this.preferences.transpose,
      filter: this.preferences.filter,
      downsample: this.preferences.downsample,
      fundamentalFilter: this.preferences.fundamentalFilter,
      useNoteFilters: this.preferences.useNoteFilters,
      noteFilter: this.preferences.noteFilter.slice(),
      octaveFilter: this.preferences.octaveFilter.slice(),
      lock: this.preferences.lockDisplay,
    };
    this.engine.config = cfg;
  }

  savePreferences(): void {
    this.store.save(this.preferences);
  }

  reloadTemperaments(): void {
    this.temperaments = loadTemperaments(this.preferences.customTemperamentsProps);
    if (this.preferences.temperamentIndex >= this.temperaments.length) {
      this.preferences.temperamentIndex = DEFAULT_TEMPER;
    }
    this.syncEngineConfig();
  }

  updatePreferences(mutate: (p: TunerPreferences) => void): void {
    mutate(this.preferences);
    if (this.preferences.solfa && this.preferences.bach) {
      this.preferences.bach = false;
    }
    if (this.preferences.temperamentIndex === DEFAULT_TEMPER) {
      this.preferences.keyIndex = 0;
    }
    this.preferences.referenceFrequency = Math.max(
      MIN_REFERENCE_FREQUENCY,
      Math.min(MAX_REFERENCE_FREQUENCY, this.preferences.referenceFrequency),
    );
    this.screenShouldStayAwake = this.preferences.keepScreenOn;
    this.syncEngineConfig();
    this.savePreferences();
  }

  toggleFilter(): void {
    this.updatePreferences((p) => {
      p.filter = !p.filter;
    });
    this.toastMessage = this.preferences.filter ? 'Audio filter on' : 'Audio filter off';
  }

  toggleZoom(): void {
    this.updatePreferences((p) => {
      p.zoom = !p.zoom;
    });
    this.toastMessage = this.preferences.zoom ? 'Spectrum zoom on' : 'Spectrum zoom off';
  }

  toggleLock(): void {
    this.updatePreferences((p) => {
      p.lockDisplay = !p.lockDisplay;
    });
    this.toastMessage = this.preferences.lockDisplay ? 'Display lock on' : 'Display lock off';
  }

  toggleStrobeOrStaff(): void {
    this.updatePreferences((p) => {
      p.strobeEnabled = !p.strobeEnabled;
    });
    this.toastMessage = this.preferences.strobeEnabled ? 'Strobe on' : 'Strobe off';
  }

  toggleScreen(): void {
    this.updatePreferences((p) => {
      p.keepScreenOn = !p.keepScreenOn;
    });
    this.toastMessage = this.preferences.keepScreenOn ? 'Keep screen on' : "Don't keep screen on";
  }

  toggleFundamental(): void {
    this.updatePreferences((p) => {
      p.fundamentalFilter = !p.fundamentalFilter;
    });
    this.toastMessage = this.preferences.fundamentalFilter
      ? 'Fundamental filter on'
      : 'Fundamental filter off';
  }

  toggleDownsample(): void {
    this.updatePreferences((p) => {
      p.downsample = !p.downsample;
    });
    this.toastMessage = this.preferences.downsample ? 'Downsampling on' : 'Downsampling off';
  }

  toggleMultipleNotes(): void {
    this.updatePreferences((p) => {
      p.multipleNotes = !p.multipleNotes;
    });
    this.toastMessage = this.preferences.multipleNotes ? 'Multiple notes on' : 'Multiple notes off';
  }

  cycleTheme(): number {
    const next = (this.preferences.theme + 1) % THEME_MODE_NAMES.length;
    this.updatePreferences((p) => {
      p.theme = next;
    });
    this.toastMessage = `Theme: ${THEME_MODE_NAMES[next]}`;
    return next;
  }

  copyResultsToClipboard(): void {
    const text = this.engine.formattedClipboardText(
      this.snapshot,
      this.preferences.multipleNotes,
    );
    this.clipboardContent = text;
    this.copyToClipboard(text);
    this.toastMessage = 'Data copied to clipboard';
  }

  temperamentBannerText(): string {
    const idx = this.preferences.temperamentIndex;
    const name =
      idx >= 0 && idx < this.temperaments.length
        ? this.temperaments[idx].name
        : 'Equal Temperament';
    if (idx === DEFAULT_TEMPER) return name;
    return `${name}  ${['C', 'C♯', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'][effectiveKeyIndex(this.preferences)]}`;
  }

  getFormattedNote(): { primary: string; accidental: string; octave: number } {
    return formattedNoteParts(
      this.snapshot.note,
      this.preferences.transpose,
      this.preferences.solfa,
      this.preferences.bach,
    );
  }
}

export { SAMPLES, OVERSAMPLE };
