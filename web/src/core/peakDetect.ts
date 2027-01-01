// SPDX-License-Identifier: GPL-3.0-only
// peakDetect.ts - Adaptive peak/amplitude envelope detector ported verbatim from PeakDetect.swift

export class PeakDetect {
  static readonly defaultLag = 32;
  static readonly defaultThreshold = 2;
  static readonly defaultInfluence = 0.5;
  static readonly defaultEpsilon = 0.01;

  index = 0;
  lag = PeakDetect.defaultLag;
  threshold = PeakDetect.defaultThreshold;
  influence = PeakDetect.defaultInfluence;
  readonly epsilon = PeakDetect.defaultEpsilon;
  peak = 0;

  data: number[] = [];
  avg: number[] = [];
  std: number[] = [];

  constructor() {
    this.begin();
  }

  begin(
    lag = PeakDetect.defaultLag,
    threshold = PeakDetect.defaultThreshold,
    influence = PeakDetect.defaultInfluence,
  ): void {
    this.index = 0;
    this.lag = Math.max(1, lag);
    this.threshold = threshold;
    this.influence = influence;
    this.peak = 0;
    this.data = new Array<number>(this.lag).fill(0.0);
    this.avg = new Array<number>(this.lag).fill(0.0);
    this.std = new Array<number>(this.lag).fill(0.0);
  }

  add(newSample: number): void {
    this.peak = 0;
    const i = this.index % this.lag;
    const j = (this.index + 1) % this.lag;
    const deviation = newSample - this.avg[i];
    if (deviation > this.threshold * this.std[i]) {
      this.data[j] = this.influence * newSample + (1.0 - this.influence) * this.data[i];
      this.peak = 1;
    } else if (deviation < -this.threshold * this.std[i]) {
      this.data[j] = this.influence * newSample + (1.0 - this.influence) * this.data[i];
      this.peak = -1;
    } else {
      this.data[j] = newSample;
    }
    this.avg[j] = this.getAvg(j, this.lag);
    this.std[j] = this.getStd(j, this.lag);
    this.index += 1;
    if (this.index >= 16383) {
      this.index = this.lag + j;
    }
  }

  getFilt(): number {
    return this.avg[this.index % this.lag];
  }

  getPeak(): number {
    return this.peak;
  }

  getAvg(start: number, len: number): number {
    let x = 0.0;
    for (let i = 0; i < len; i++) {
      x += this.data[(start + i) % this.lag];
    }
    return x / len;
  }

  getPoint(start: number, len: number): number {
    let xi = 0.0;
    for (let i = 0; i < len; i++) {
      const v = this.data[(start + i) % this.lag];
      xi += v * v;
    }
    return xi / len;
  }

  getStd(start: number, len: number): number {
    const x1 = this.getAvg(start, len);
    const x2 = this.getPoint(start, len);
    const variance = x2 - x1 * x1;
    if (variance > -this.epsilon && variance < this.epsilon) return 0.0;
    return Math.sqrt(Math.max(0.0, variance));
  }
}
