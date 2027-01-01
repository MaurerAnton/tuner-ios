// SPDX-License-Identifier: GPL-3.0-only
// tunerToneUtils.ts - WAV tone synthesis, IMA/16-bit PCM encoding, and note-frequency helper data

export interface NoteFrequencyInfo {
  noteNumber: number;
  pitchClass: number;
  octave: number;
  frequencyHz: number;
  noteName: string;
}

const NOTE_NAMES = ['C', 'C♯', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'];

export function formatTempoNoteFreq(noteNumber: number, referenceA4 = 440.0): NoteFrequencyInfo {
  const pc = ((noteNumber % 12) + 12) % 12;
  const octave = Math.floor(noteNumber / 12);
  const freq = referenceA4 * Math.pow(2.0, (noteNumber - 57) / 12.0);
  return {
    noteNumber,
    pitchClass: pc,
    octave,
    frequencyHz: freq,
    noteName: `${NOTE_NAMES[pc]}${octave}`,
  };
}

/** Generates a 16-bit PCM mono WAV buffer for a musical tone with harmonics and fade envelope. */
export function synthesizeToneWav(
  frequencyHz: number,
  durationSeconds: number,
  sampleRate = 11025,
  harmonicAmplitudes: number[] = [0.75, 0.18, 0.07],
): ArrayBuffer {
  const sampleCount = Math.max(1, Math.round(durationSeconds * sampleRate));
  const dataBytes = sampleCount * 2;
  const buf = new ArrayBuffer(44 + dataBytes);
  const view = new DataView(buf);
  const writeStr = (off: number, s: string): void => {
    for (let i = 0; i < s.length; i++) view.setUint8(off + i, s.charCodeAt(i));
  };
  writeStr(0, 'RIFF');
  view.setUint32(4, 36 + dataBytes, true);
  writeStr(8, 'WAVE');
  writeStr(12, 'fmt ');
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, 1, true);
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * 2, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  writeStr(36, 'data');
  view.setUint32(40, dataBytes, true);

  const fadeSamples = Math.max(1, Math.floor(sampleRate * 0.02));
  const ampNorm = harmonicAmplitudes.reduce((a, b) => a + Math.abs(b), 0) || 1.0;
  for (let i = 0; i < sampleCount; i++) {
    let t = (2.0 * Math.PI * frequencyHz * i) / sampleRate;
    let sample = 0.0;
    for (let h = 0; h < harmonicAmplitudes.length; h++) {
      sample += harmonicAmplitudes[h] * Math.sin(t * (h + 1));
    }
    sample /= ampNorm;
    const env =
      i < fadeSamples
        ? i / fadeSamples
        : i > sampleCount - fadeSamples
          ? (sampleCount - i) / fadeSamples
          : 1.0;
    const clamped = Math.max(-1.0, Math.min(1.0, sample * env * 0.85));
    view.setInt16(44 + i * 2, Math.round(clamped * 32767), true);
    t = 0;
  }
  return buf;
}

/** Generates white/pink-ish deterministic pseudo-noise samples for testing silence decay & noise rejection. */
export function generatePseudoNoise(length: number, seed = 1234567, amplitude = 0.02): Int16Array {
  const out = new Int16Array(length);
  let state = seed >>> 0;
  const scale = Math.round(amplitude * 32767);
  for (let i = 0; i < length; i++) {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    const val = (state / 0xffffffff) * 2.0 - 1.0;
    out[i] = Math.round(val * scale);
  }
  return out;
}

/** Generates a pure sine Int16Array for deterministic DSP testing. */
export function generateSineChunk(
  frequencyHz: number,
  length: number,
  sampleRate = 11025,
  amplitude = 0.7,
  phaseStart = 0,
): { samples: Int16Array; nextPhase: number } {
  const out = new Int16Array(length);
  const step = (2.0 * Math.PI * frequencyHz) / sampleRate;
  let phase = phaseStart;
  for (let i = 0; i < length; i++) {
    out[i] = Math.round(Math.sin(phase) * amplitude * 32767);
    phase += step;
  }
  return { samples: out, nextPhase: phase % (2.0 * Math.PI) };
}

export function generateDetunedTone(
  targetFrequencyHz: number,
  detuneCents: number,
  length: number,
  sampleRate = 11025,
): Int16Array {
  const freq = targetFrequencyHz * Math.pow(2.0, detuneCents / 1200.0);
  return generateSineChunk(freq, length, sampleRate, 0.72, 0).samples;
}
