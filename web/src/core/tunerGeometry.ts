// SPDX-License-Identifier: GPL-3.0-only
// tunerGeometry.ts - High-level Canvas drawing & layout geometry helpers for Tuner displays

import {
  MeterGeometry,
  ScopeTraceGeometry,
  SignalMeterGeometry,
  SpectrumBinMapping,
  StaffNoteLayoutUtil,
} from './displayGeometry';

export { MeterGeometry, ScopeTraceGeometry, SignalMeterGeometry, SpectrumBinMapping, StaffNoteLayoutUtil };

export interface Point2D {
  x: number;
  y: number;
}

export function polarPoint(
  centerX: number,
  centerY: number,
  radius: number,
  angleDeg: number,
): Point2D {
  const rad = (angleDeg * Math.PI) / 180.0;
  return {
    x: centerX + radius * Math.sin(rad),
    y: centerY - radius * Math.cos(rad),
  };
}

export function computeStaffPosition(
  noteNumber: number,
  transpose: number,
  centerX: number,
  centerY: number,
  lineHeight: number,
  lineWidth: number,
): Point2D {
  const layout = StaffNoteLayoutUtil.compute(noteNumber, transpose);
  return {
    x: centerX + layout.dxInLineWidths * lineWidth,
    y: centerY + layout.dyInLineHeights * lineHeight,
  };
}

export function computeScopeMaxAmplitude(samples: ArrayLike<number>): number {
  let peak = 4096.0;
  for (let i = 0; i < samples.length; i++) {
    const a = Math.abs(samples[i]);
    if (a > peak) peak = a;
  }
  return peak;
}

export function computeSignalBarHeight(signal: number): number {
  return SignalMeterGeometry.barFraction(signal);
}

export interface StrobeBlendColors {
  foreground: string;
  background: string;
  mid: string;
}

export function argbToCss(argb: number): string {
  const a = ((argb >>> 24) & 0xff) / 255.0;
  const r = (argb >>> 16) & 0xff;
  const g = (argb >>> 8) & 0xff;
  const b = argb & 0xff;
  return `rgba(${r}, ${g}, ${b}, ${a.toFixed(3)})`;
}

export function blendArgbHex(fg: number, bg: number): string {
  const r = Math.round((((fg >>> 16) & 0xff) + ((bg >>> 16) & 0xff)) / 2);
  const g = Math.round((((fg >>> 8) & 0xff) + ((bg >>> 8) & 0xff)) / 2);
  const b = Math.round(((fg & 0xff) + (bg & 0xff)) / 2);
  return `rgb(${r}, ${g}, ${b})`;
}

export function resolveStrobeColors(
  foregroundARGB: number,
  backgroundARGB: number,
): StrobeBlendColors {
  return {
    foreground: argbToCss(foregroundARGB),
    background: argbToCss(backgroundARGB),
    mid: blendArgbHex(foregroundARGB, backgroundARGB),
  };
}
