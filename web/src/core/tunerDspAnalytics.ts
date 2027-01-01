// SPDX-License-Identifier: GPL-3.0-only
// tunerDspAnalytics.ts - Pitch math helpers, WAV tone generator, note-frequency converter, and A4 calibration calculations

import {
  BUILTIN_RATIOS,
  EQUAL_INDEX,
  adjustmentRatio,
  type Temperament,
} from './temperament';
import { PeakDetect } from './peakDetect';

export interface HarmonicProfile {
  name: string;
  amplitudes: number[];
}

export const HARMONIC_PROFILES: HarmonicProfile[] = [
  { name: 'Pure Sine', amplitudes: [1.0] },
  { name: 'Warm Flute', amplitudes: [0.85, 0.25, 0.08] },
  { name: 'Concert A440', amplitudes: [0.72, 0.16, 0.08, 0.04] },
  { name: 'Brass Bright', amplitudes: [0.55, 0.32, 0.22, 0.15, 0.08, 0.04] },
  { name: 'Strings Rich', amplitudes: [0.45, 0.30, 0.20, 0.14, 0.09, 0.05, 0.03] },
];

export function frequencyToNoteNumber(freqHz: number, referenceA4 = 440.0): number {
  if (freqHz <= 0 || referenceA4 <= 0) return 0;
  const cf = -12.0 * Math.log2(referenceA4 / freqHz);
  const rounded = Math.round(cf);
  const note = rounded + 57;
  return note < 0 ? 0 : note;
}

export function noteNumberToFrequency(noteNumber: number, referenceA4 = 440.0): number {
  const semitones = noteNumber - 57;
  return referenceA4 * Math.pow(2.0, semitones / 12.0);
}

export function centsDeviation(measuredHz: number, targetHz: number): number {
  if (measuredHz <= 0 || targetHz <= 0) return 0;
  const c = -12.0 * Math.log2(targetHz / measuredHz) * 100.0;
  if (!Number.isFinite(c) || Math.abs(c) > 60.0) return 0;
  return c === 0 ? 0 : c;
}

export interface TemperamentDeviationTable {
  temperamentName: string;
  keyIndex: number;
  centsByPitchClass: number[];
  wolfPairIndex: number;
  maxCentsDeviation: number;
}

/** Computes exact cent deviations (relative to Equal Temperament) across all 12 pitch classes. */
export function buildTemperamentDeviationTable(
  temp: Temperament,
  keyIndex: number,
): TemperamentDeviationTable {
  const centsByPitchClass: number[] = [];
  let maxAbs = 0;
  for (let pc = 0; pc < 12; pc++) {
    const ratio = adjustmentRatio(pc, keyIndex, temp.ratios, BUILTIN_RATIOS[EQUAL_INDEX]);
    const cents = 1200.0 * Math.log2(ratio);
    centsByPitchClass.push(cents);
    if (Math.abs(cents) > maxAbs) maxAbs = Math.abs(cents);
  }
  // For Meantone (-1/4), check the residual fifth error
  const fifth = Math.abs(centsByPitchClass[7]);
  return {
    temperamentName: temp.name,
    keyIndex,
    centsByPitchClass,
    wolfPairIndex: fifth > 10 ? 7 : 0,
    maxCentsDeviation: maxAbs,
  };
}

export interface TemperamentRankingEntry {
  id: number;
  name: string;
  color: string;
  isEqual: boolean;
  isWellTempered: boolean;
  description: string;
}

export const TEMPERAMENT_METADATA: TemperamentRankingEntry[] = [
  { id: 0, name: 'Kirnberger II', color: 'Kirnberger', isEqual: false, isWellTempered: true, description: 'Subtle historical keyboard tuning' },
  { id: 1, name: 'Kirnberger III', color: 'Kirnberger', isEqual: false, isWellTempered: true, description: 'Balanced thirds and fifths' },
  { id: 2, name: 'Werckmeister III', color: 'Werckmeister', isEqual: false, isWellTempered: true, description: 'Classic German circular temperament' },
  { id: 3, name: 'Werckmeister IV', color: 'Werckmeister', isEqual: false, isWellTempered: true, description: 'Strong key color contrast' },
  { id: 4, name: 'Werckmeister V', color: 'Werckmeister', isEqual: false, isWellTempered: true, description: 'Pure thirds in central keys' },
  { id: 5, name: 'Werckmeister VI', color: 'Werckmeister', isEqual: false, isWellTempered: true, description: 'Smooth baroque circulation' },
  { id: 6, name: 'Bach (Klais)', color: 'Bach', isEqual: false, isWellTempered: true, description: 'Klais organ direct Hz table' },
  { id: 7, name: 'Just (Barbour)', color: 'Just', isEqual: false, isWellTempered: false, description: 'Pure 5/4 major third in C' },
  { id: 8, name: 'Equal Temperament', color: 'Modern', isEqual: true, isWellTempered: true, description: 'Standard twelve-tone equal temperament' },
  { id: 9, name: 'Pythagorean', color: 'Ancient', isEqual: false, isWellTempered: false, description: 'Pure 3/2 fifths' },
  { id: 11, name: 'Meantone (-1/4)', color: 'Meantone', isEqual: false, isWellTempered: false, description: 'Pure 5/4 major thirds' },
  { id: 19, name: 'Vallotti', color: 'Vallotti', isEqual: false, isWellTempered: true, description: 'String quartet circular temperament' },
  { id: 31, name: 'Lehman-Bach', color: 'Lehman', isEqual: false, isWellTempered: true, description: 'Well-tempered clavier reconstruction' },
];

export interface PitchStabilityMetrics {
  meanCents: number;
  stdDevCents: number;
  peakToPeakCents: number;
  inTuneRatio: number;
}

/** Summarizes tuning stability over a window of cent samples. */
export function summarizePitchStability(samples: number[], toleranceCents = 5.0): PitchStabilityMetrics {
  if (samples.length === 0) {
    return { meanCents: 0, stdDevCents: 0, peakToPeakCents: 0, inTuneRatio: 0 };
  }
  let min = Infinity;
  let max = -Infinity;
  let sum = 0;
  let inTune = 0;
  for (const s of samples) {
    if (s < min) min = s;
    if (s > max) max = s;
    sum += s;
    if (Math.abs(s) <= toleranceCents) inTune++;
  }
  const mean = sum / samples.length;
  let variance = 0;
  for (const s of samples) variance += (s - mean) ** 2;
  variance /= samples.length;
  return {
    meanCents: mean,
    stdDevCents: Math.sqrt(variance),
    peakToPeakCents: max - min,
    inTuneRatio: inTune / samples.length,
  };
}

export interface EnvelopePeakSummary {
  filtered: number;
  peak: number;
  lag: number;
}

export function measureEnvelopePeaks(samples: number[], lag = 8, threshold = 2, influence = 0.5): EnvelopePeakSummary[] {
  const pd = new PeakDetect();
  pd.begin(lag, threshold, influence);
  const results: EnvelopePeakSummary[] = [];
  for (const s of samples) {
    pd.add(s);
    results.push({ filtered: pd.getFilt(), peak: pd.getPeak(), lag });
  }
  return results;
}

export interface StrobePhaseSpeed {
  beatFrequencyHz: number;
  patternPixelsPerSecond: number;
}

/** Computes strobe scrolling velocity from measured pitch error and block size. */
export function computeStrobeSpeed(
  measuredHz: number,
  referenceHz: number,
  blockWidthPx: number,
): StrobePhaseSpeed {
  if (measuredHz <= 0 || referenceHz <= 0) return { beatFrequencyHz: 0, patternPixelsPerSecond: 0 };
  const beatFrequencyHz = measuredHz - referenceHz;
  return {
    beatFrequencyHz,
    patternPixelsPerSecond: beatFrequencyHz * blockWidthPx,
  };
}
