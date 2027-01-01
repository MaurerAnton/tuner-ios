// SPDX-License-Identifier: GPL-3.0-only
// tunerEngine.ts - Exact DSP pitch engine ported verbatim from TunerEngine.swift (16384-pt FFT, 16x oversample phase refinement, 32 temperaments)

import { RealFFT } from './fft';
import { PeakDetect } from './peakDetect';
import {
  BUILTIN_RATIOS,
  C5_OFFSET,
  EQUAL_INDEX,
  OCTAVE,
  Temperament,
  adjustmentRatio,
  loadTemperaments,
} from './temperament';

export const MAXIMA_COUNT = 8;
export const OVERSAMPLE = 16;
export const SAMPLES = 16384;
export const RANGE = Math.floor((SAMPLES * 7) / 16);
export const STEP = SAMPLES / OVERSAMPLE; // 1024
export const BUFFER_SIZE = 4096;
export const TUNER_RATE = 11025;
export const TIMER_COUNT = 24;
export const MINIMUM_MAGNITUDE = 0.5;
export const SPAN = 0.6;
export const MARGIN = 60.0;
export const BUTTERWORTH_G = 3.023332184e1;
export const BUTTERWORTH_K = 0.9338478249;

export interface MaximaEntry {
  frequency: number;
  reference: number;
  note: number;
}

export interface TunerEngineConfig {
  referenceFrequency: number;
  temperamentRatios: number[];
  key: number;
  transpose: number;
  filter: boolean;
  downsample: boolean;
  fundamentalFilter: boolean;
  useNoteFilters: boolean;
  noteFilter: boolean[];
  octaveFilter: boolean[];
  lock: boolean;
}

export function defaultEngineConfig(): TunerEngineConfig {
  return {
    referenceFrequency: 440.0,
    temperamentRatios: BUILTIN_RATIOS[EQUAL_INDEX],
    key: 0,
    transpose: 0,
    filter: false,
    downsample: false,
    fundamentalFilter: false,
    useNoteFilters: false,
    noteFilter: new Array<boolean>(12).fill(true),
    octaveFilter: new Array<boolean>(9).fill(true),
    lock: false,
  };
}

export interface TunerSnapshot {
  sampleRate: number;
  signalLevel: number;
  frequency: number;
  nearest: number;
  lower: number;
  higher: number;
  difference: number;
  cents: number;
  note: number;
  count: number;
  maxima: MaximaEntry[];
  fps: number;
  isLocked: boolean;
}

export function makeEmptySnapshot(sampleRate = TUNER_RATE): TunerSnapshot {
  return {
    sampleRate,
    signalLevel: 0,
    frequency: 0,
    nearest: 0,
    lower: 0,
    higher: 0,
    difference: 0,
    cents: 0,
    note: 0,
    count: 0,
    maxima: [],
    fps: sampleRate / SAMPLES,
    isLocked: false,
  };
}

export class TunerEngine {
  config: TunerEngineConfig = defaultEngineConfig();

  buffer: Float64Array;
  data: Int16Array;
  sampleRate: number;

  xa: Float64Array;
  x2: Float64Array;
  x3: Float64Array;
  x4: Float64Array;
  x5: Float64Array;
  maxima: MaximaEntry[];

  signal = 0;
  lower = 0;
  higher = 0;
  nearest = 0;
  frequency = 0;
  difference = 0;
  cents = 0;
  fps: number;
  count = 0;
  note = 0;
  timer = 0;

  private xp: Float64Array;
  private xf: Float64Array;
  private dx: Float64Array;
  private xv = [0.0, 0.0];
  private yv = [0.0, 0.0];
  private fftReal: Float64Array;
  private fftImag: Float64Array;
  private readonly fft: RealFFT;
  private readonly peakDetect = new PeakDetect();
  private dmax = 0.0;
  private expect: number;

  constructor(sampleRate = TUNER_RATE) {
    this.sampleRate = sampleRate > 0 ? sampleRate : TUNER_RATE;
    this.buffer = new Float64Array(SAMPLES);
    this.data = new Int16Array(STEP);
    this.xa = new Float64Array(RANGE);
    this.x2 = new Float64Array(Math.floor(RANGE / 2));
    this.x3 = new Float64Array(Math.floor(RANGE / 3));
    this.x4 = new Float64Array(Math.floor(RANGE / 4));
    this.x5 = new Float64Array(Math.floor(RANGE / 5));
    this.xp = new Float64Array(RANGE);
    this.xf = new Float64Array(RANGE);
    this.dx = new Float64Array(RANGE);
    this.fftReal = new Float64Array(SAMPLES);
    this.fftImag = new Float64Array(SAMPLES);
    this.maxima = Array.from({ length: MAXIMA_COUNT }, () => ({
      frequency: 0,
      reference: 0,
      note: 0,
    }));
    this.fft = new RealFFT(SAMPLES);
    this.fps = this.sampleRate / SAMPLES;
    this.expect = (2.0 * Math.PI * STEP) / SAMPLES;
  }

  resetState(): void {
    this.buffer.fill(0.0);
    this.xa.fill(0.0);
    this.xp.fill(0.0);
    this.xf.fill(0.0);
    this.dx.fill(0.0);
    for (const m of this.maxima) {
      m.frequency = 0;
      m.reference = 0;
      m.note = 0;
    }
    this.xv = [0.0, 0.0];
    this.yv = [0.0, 0.0];
    this.dmax = 0.0;
    this.signal = 0.0;
    this.lower = 0.0;
    this.higher = 0.0;
    this.nearest = 0.0;
    this.frequency = 0.0;
    this.difference = 0.0;
    this.cents = 0.0;
    this.count = 0;
    this.note = 0;
    this.timer = 0;
    this.peakDetect.begin();
  }

  updateSampleRate(rate: number): void {
    const clamped = Math.max(4000, Math.min(96000, Math.round(rate)));
    this.sampleRate = clamped;
    this.fps = clamped / SAMPLES;
    this.expect = (2.0 * Math.PI * STEP) / SAMPLES;
    this.resetState();
  }

  process(samples: ArrayLike<number>): TunerSnapshot {
    if (samples.length === 0) return this.snapshot();
    let offset = 0;
    while (offset < samples.length) {
      const take = Math.min(STEP, samples.length - offset);
      const tailStart = STEP - take;
      this.data.fill(0, 0, tailStart);
      for (let i = 0; i < take; i++) {
        this.data[tailStart + i] = samples[offset + i];
      }
      offset += take;
      this.processSingleFrame();
    }
    return this.snapshot();
  }

  snapshot(): TunerSnapshot {
    return {
      sampleRate: this.sampleRate,
      signalLevel: this.signal,
      frequency: this.frequency,
      nearest: this.nearest,
      lower: this.lower,
      higher: this.higher,
      difference: this.difference,
      cents: this.cents,
      note: this.note,
      count: this.count,
      maxima: this.maxima.slice(0, this.count).map((m) => ({ ...m })),
      fps: this.fps,
      isLocked: this.config.lock,
    };
  }

  processSingleFrame(): void {
    const stepCount = STEP;
    const totalSamples = SAMPLES;
    // Shift main data buffer
    this.buffer.copyWithin(0, stepCount, totalSamples);

    let rm = 0.0;
    const g = BUTTERWORTH_G;
    const k = BUTTERWORTH_K;
    const base = totalSamples - stepCount;
    for (let i = 0; i < stepCount; i++) {
      this.xv[0] = this.xv[1];
      this.xv[1] = this.data[i] / g;
      this.yv[0] = this.yv[1];
      this.yv[1] = this.xv[0] + this.xv[1] + k * this.yv[0];
      this.buffer[base + i] = this.config.filter ? this.yv[1] : this.data[i];
      const v = this.data[i] / 32768.0;
      rm += v * v;
    }
    rm /= stepCount;
    this.signal = Math.sqrt(rm);

    if (this.dmax < 4096.0) this.dmax = 4096.0;
    const norm = this.dmax;
    this.dmax = 0.0;

    for (let i = 0; i < totalSamples; i++) {
      const mag = Math.abs(this.buffer[i]);
      if (this.dmax < mag) this.dmax = mag;
      const window = 0.5 - 0.5 * Math.cos((2.0 * Math.PI * i) / totalSamples);
      this.fftReal[i] = (this.buffer[i] / norm) * window;
      this.fftImag[i] = 0.0;
    }

    this.fft.forward(this.fftReal, this.fftImag, true);

    const range = RANGE;
    const oversample = OVERSAMPLE;
    const ref = this.config.referenceFrequency;

    for (let i = 1; i < range; i++) {
      const real = this.fftReal[i];
      const imag = this.fftImag[i];
      this.xa[i] = Math.hypot(real, imag);

      const p = Math.atan2(imag, real);
      let dp = this.xp[i] - p;
      this.xp[i] = p;
      dp -= i * this.expect;

      let qpd = Math.trunc(dp / Math.PI);
      if (qpd >= 0) qpd += qpd & 1;
      else qpd -= qpd & 1;
      dp -= Math.PI * qpd;

      const df = (oversample * dp) / (2.0 * Math.PI);
      this.xf[i] = i * this.fps + df * this.fps;
      this.dx[i] = this.xa[i] - this.xa[i - 1];
    }

    if (this.config.downsample) {
      for (let i = 0; i < Math.floor(range / 2); i++) {
        this.x2[i] = this.xa[i * 2] + this.xa[i * 2 + 1];
      }
      for (let i = 0; i < Math.floor(range / 3); i++) {
        this.x3[i] = this.xa[i * 3] + this.xa[i * 3 + 1] + this.xa[i * 3 + 2];
      }
      for (let i = 0; i < Math.floor(range / 4); i++) {
        this.x4[i] =
          this.xa[i * 4] + this.xa[i * 4 + 1] + this.xa[i * 4 + 2] + this.xa[i * 4 + 3];
      }
      for (let i = 0; i < Math.floor(range / 5); i++) {
        this.x5[i] =
          this.xa[i * 5] +
          this.xa[i * 5 + 1] +
          this.xa[i * 5 + 2] +
          this.xa[i * 5 + 3] +
          this.xa[i * 5 + 4];
      }
      for (let i = 1; i < range; i++) {
        this.xa[i] *= i < Math.floor(range / 2) ? this.x2[i] : 0.0;
        this.xa[i] *= i < Math.floor(range / 3) ? this.x3[i] : 0.0;
        this.xa[i] *= i < Math.floor(range / 4) ? this.x4[i] : 0.0;
        this.xa[i] *= i < Math.floor(range / 5) ? this.x5[i] : 0.0;
        this.dx[i] = this.xa[i] - this.xa[i - 1];
      }
    }

    let maxVal = 0.0;
    this.count = 0;
    let limit = range - 1;
    const equalRatios = BUILTIN_RATIOS[EQUAL_INDEX];
    const activeTemperRatios =
      this.config.temperamentRatios.length >= 12
        ? this.config.temperamentRatios
        : equalRatios;

    if (limit > 1) {
      let idx = 1;
      while (idx < limit) {
        const denom = Math.max(this.xf[idx], 1e-9);
        const cf = -12.0 * Math.log2(ref / denom);
        if (!Number.isFinite(cf)) {
          idx++;
          continue;
        }
        const roundedCF = Math.round(cf);
        if (!(roundedCF > -200.0 && roundedCF < 200.0)) {
          idx++;
          continue;
        }
        const candidateNote = roundedCF + C5_OFFSET;
        if (candidateNote < 0) {
          idx++;
          continue;
        }
        if (
          this.config.fundamentalFilter &&
          this.count > 0 &&
          candidateNote % OCTAVE !== this.maxima[0].note % OCTAVE
        ) {
          idx++;
          continue;
        }
        if (this.config.useNoteFilters) {
          const n = candidateNote % OCTAVE;
          const o = Math.floor(candidateNote / OCTAVE);
          if (o >= this.config.octaveFilter.length) {
            idx++;
            continue;
          }
          if (!this.config.noteFilter[n] || !this.config.octaveFilter[o]) {
            idx++;
            continue;
          }
        }
        if (this.xa[idx] > maxVal) {
          maxVal = this.xa[idx];
          this.frequency = this.xf[idx];
        }
        if (
          !this.config.lock &&
          this.count < MAXIMA_COUNT &&
          this.xa[idx] > MINIMUM_MAGNITUDE &&
          this.xa[idx] > maxVal / 4.0 &&
          this.dx[idx] > 0.0 &&
          this.dx[idx + 1] < 0.0
        ) {
          const m = this.maxima[this.count];
          m.frequency = this.xf[idx];
          m.note = candidateNote;
          const adjust = adjustmentRatio(
            candidateNote,
            this.config.key,
            activeTemperRatios,
            equalRatios,
          );
          m.reference = ref * Math.pow(2.0, roundedCF / 12.0) * adjust;
          if (!this.config.downsample && limit > idx * 2) {
            limit = Math.max(idx * 2 - 1, 1);
          }
          this.count++;
        }
        idx++;
      }
    }

    this.peakDetect.add(maxVal);

    let found = false;
    if (maxVal > MINIMUM_MAGNITUDE) {
      found = true;
      if (!this.config.downsample && this.count > 0) {
        this.frequency = this.maxima[0].frequency;
      }
      const denom = Math.max(this.frequency, 1e-9);
      let cf = -12.0 * Math.log2(ref / denom);
      if (!Number.isFinite(cf) || Number.isNaN(cf)) {
        cf = 0.0;
        found = false;
      }
      const rnd = Math.round(cf);
      const safeRounded = rnd > -200.0 && rnd < 200.0 ? rnd : 0.0;
      let newNote = safeRounded + C5_OFFSET;
      if (newNote < 0) {
        newNote = 0;
        found = false;
      }
      this.note = newNote;
      const adjust = adjustmentRatio(
        newNote,
        this.config.key,
        activeTemperRatios,
        equalRatios,
      );
      this.nearest = ref * Math.pow(2.0, safeRounded / 12.0) * adjust;
      this.lower = ref * Math.pow(2.0, (safeRounded - SPAN) / 12.0) * adjust;
      this.higher = ref * Math.pow(2.0, (safeRounded + SPAN) / 12.0) * adjust;

      let df = 1000.0;
      for (let i = 0; i < this.count; i++) {
        const dist = Math.abs(this.maxima[i].frequency - this.nearest);
        if (dist < df) {
          df = dist;
          this.frequency = this.maxima[i].frequency;
        }
      }
      let computedCents = -12.0 * Math.log2(this.nearest / Math.max(this.frequency, 1e-9)) * 100.0;
      if (Number.isNaN(computedCents) || !Number.isFinite(computedCents)) {
        computedCents = 0.0;
        found = false;
      }
      if (Math.abs(computedCents) > MARGIN) {
        computedCents = 0.0;
        found = false;
      }
      this.cents = computedCents;
      this.difference = this.frequency - this.nearest;
    }

    if (found) {
      this.timer = 0;
    } else if (!this.config.lock) {
      if (this.timer > TIMER_COUNT) {
        this.difference = 0.0;
        this.frequency = 0.0;
        this.nearest = 0.0;
        this.higher = 0.0;
        this.lower = 0.0;
        this.cents = 0.0;
        this.count = 0;
        this.note = 0;
      }
    }
    this.timer++;
  }

  formattedClipboardText(snapshot: TunerSnapshot, multiple: boolean): string {
    const notes = ['C', 'C', 'D', 'E', 'E', 'F', 'F', 'G', 'A', 'A', 'B', 'B'];
    const sharps = ['', '♯', '', '♭', '', '', '♯', '', '♭', '', '♭', ''];
    const transpose = this.config.transpose;
    const octave = OCTAVE;
    const lineFor = (
      noteNum: number,
      refF: number,
      freqF: number,
      centsVal: number,
      diffVal: number,
    ): string => {
      const nIdx = (((noteNum - transpose + octave) % octave) + octave) % octave;
      const oct = Math.floor((noteNum - transpose) / octave);
      const sign = centsVal >= 0 ? '+' : '';
      const diffSign = diffVal >= 0 ? '+' : '';
      return `${notes[nIdx]}${sharps[nIdx]}${oct}\t${sign}${centsVal.toFixed(2)}¢\t${refF.toFixed(2)}Hz\t${freqF.toFixed(2)}Hz\t${diffSign}${diffVal.toFixed(2)}Hz\n`;
    };
    if (multiple && snapshot.count > 0) {
      let text = '';
      for (let i = 0; i < snapshot.count; i++) {
        const m = snapshot.maxima[i];
        const c = -12.0 * Math.log2(m.reference / m.frequency) * 100.0;
        if (!Number.isFinite(c)) continue;
        text += lineFor(m.note, m.reference, m.frequency, c, m.reference - m.frequency);
      }
      return text;
    }
    return lineFor(
      snapshot.note,
      snapshot.nearest,
      snapshot.frequency,
      snapshot.cents,
      snapshot.difference,
    );
  }
}

export function formattedNoteParts(
  noteNumber: number,
  transpose: number,
  solfa: boolean,
  bach: boolean,
): { primary: string; accidental: string; octave: number } {
  const idx = (((noteNumber - transpose + OCTAVE) % OCTAVE) + OCTAVE) % OCTAVE;
  const oct = Math.floor((noteNumber - transpose) / OCTAVE);
  const notes = ['C', 'C', 'D', 'E', 'E', 'F', 'F', 'G', 'A', 'A', 'B', 'B'];
  const bachs = ['C', 'C', 'D', 'E', 'E', 'F', 'F', 'G', 'A', 'A', 'B', 'H'];
  const solfaNames = ['Do', 'Do', 'Re', 'Mi', 'Mi', 'Fa', 'Fa', 'Sol', 'La', 'La', 'Si', 'Si'];
  const sharps = ['', '♯', '', '♭', '', '', '♯', '', '♭', '', '♭', ''];
  const bachFlats = ['', '♯', '', '♭', '', '', '♯', '', '♭', '', '', ''];
  const primary = solfa ? solfaNames[idx] : bach ? bachs[idx] : notes[idx];
  const accidental = bach ? bachFlats[idx] : sharps[idx];
  return { primary, accidental, octave: oct };
}

export { loadTemperaments, type Temperament };
