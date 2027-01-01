// SPDX-License-Identifier: GPL-3.0-only
// displayGeometry.ts - Pure layout & geometry calculations ported verbatim from TunerCore/DisplayGeometry.swift

export interface StaffNoteLayout {
  noteNumber: number;
  index: number;
  originalOctave: number;
  wrappedOctave: number;
  scaleOffset: number;
  accidentalKind: number;
  dxInLineWidths: number;
  dyInLineHeights: number;
}

const ACCIDENTALS = [0, 1, 0, 2, 0, 0, 1, 0, 2, 0, 2, 0];
const SCALE_OFFSETS = [0, 0, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6];

export const StaffNoteLayoutUtil = {
  natural: 0,
  sharp: 1,
  flat: 2,
  accidentals: ACCIDENTALS,
  scaleOffsets: SCALE_OFFSETS,
  compute(noteNumber: number, transpose: number): StaffNoteLayout {
    const octaveUnit = 12;
    const note = noteNumber - transpose;
    const index = (((note + octaveUnit) % octaveUnit) + octaveUnit) % octaveUnit;
    const originalOctave = Math.floor(note / octaveUnit);
    let octave = originalOctave;
    if (octave >= 6) {
      octave -= 2;
    } else if (octave === 0 && index <= 1) {
      octave += 4;
    } else if (octave <= 1 || (octave === 2 && index <= 1)) {
      octave += 2;
    }
    const scaleOffset = SCALE_OFFSETS[index];
    const dx = octave * 3.5 + scaleOffset * 0.5;
    const dy = octave * 3.5 + scaleOffset * 0.5;
    return {
      noteNumber,
      index,
      originalOctave,
      wrappedOctave: octave,
      scaleOffset,
      accidentalKind: ACCIDENTALS[index],
      dxInLineWidths: dx,
      dyInLineHeights: dy,
    };
  },
};

export const ScopeTraceGeometry = {
  findSyncIndex(data: ArrayLike<number>): number {
    if (data.length <= 1) return 0;
    let maxdx = 0;
    let n = 0;
    for (let i = 1; i < data.length; i++) {
      const dx = data[i] - data[i - 1];
      if (maxdx < dx) {
        maxdx = dx;
        n = i;
      }
      if (maxdx > 0 && dx < 0) break;
    }
    return n;
  },
  normalizedPoints(
    data: ArrayLike<number>,
    syncIndex: number,
    maxNormalize = 4096.0,
  ): { x: number; y: number }[] {
    if (data.length <= syncIndex + 1) return [];
    const available = data.length - syncIndex;
    let peak = Math.max(4096.0, maxNormalize);
    for (let i = 0; i < available; i++) {
      const v = Math.abs(data[syncIndex + i]);
      if (v > peak) peak = v;
    }
    const points: { x: number; y: number }[] = [];
    for (let i = 0; i < available; i++) {
      const x = i / Math.max(1, available - 1);
      const y = Math.max(-1.0, Math.min(1.0, data[syncIndex + i] / peak));
      points.push({ x, y });
    }
    return points;
  },
};

export const SpectrumBinMapping = {
  logX(bin: number, length: number): number {
    if (length <= 1 || bin <= 0) return 0.0;
    const lnLen = Math.log(length);
    const val = Math.log(Math.max(1.0, bin)) / lnLen;
    return Math.max(0.0, Math.min(1.0, val));
  },
  staffGlyphTransform(
    centerX: number,
    centerY: number,
    scale: number,
    translateX: number,
    translateY: number,
  ): { a: number; d: number; tx: number; ty: number } {
    const s = Math.abs(scale);
    return {
      a: s,
      d: -s,
      tx: translateX - s * centerX,
      ty: translateY + s * centerY,
    };
  },
  zoomBounds(
    lowerHz: number,
    higherHz: number,
    nearestHz: number,
    fps: number,
  ): { lowerBin: number; higherBin: number; nearestBin: number } {
    if (fps <= 0) return { lowerBin: 0, higherBin: 1, nearestBin: 0.5 };
    const l = lowerHz / fps;
    const h = higherHz / fps;
    const n = nearestHz / fps;
    return {
      lowerBin: Math.min(l, n - 0.25),
      higherBin: Math.max(h, n + 0.25),
      nearestBin: n,
    };
  },
  zoomedX(freqHz: number, lowerHz: number, nearestHz: number): number {
    const span = nearestHz - lowerHz;
    if (Math.abs(span) <= 1e-9) return 0.5;
    return ((freqHz - lowerHz) / span) * 0.5;
  },
};

export const MeterGeometry = {
  maxCents: 50.0,
  xScaleDivisor: 11.0,
  stepInertia(previous: number, target: number, rounds = 20.0): number {
    return (previous * (rounds - 1.0) + target) / rounds;
  },
  normalizedNeedle(cents: number): number {
    const clamped = Math.max(-50.0, Math.min(50.0, cents));
    return clamped / 50.0;
  },
};

export const SignalMeterGeometry = {
  scale: Math.log(0.01),
  stepSignal(previous: number, current: number): number {
    if (previous < current) return (previous * 4.0 + current) / 5.0;
    return (previous * 9.0 + current) / 10.0;
  },
  barFraction(signal: number): number {
    if (signal <= 0) return 0.0;
    const v = Math.log(signal) / SignalMeterGeometry.scale;
    return Math.max(0.0, Math.min(1.0, v));
  },
};
