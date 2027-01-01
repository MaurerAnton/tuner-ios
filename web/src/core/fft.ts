// SPDX-License-Identifier: GPL-3.0-only
// fft.ts - Double-precision radix-2 FFT matching RealFFT.swift / upstream Tuner.fftr (+j inverse sign, 1/sqrt(N) scaling)

export class RealFFT {
  readonly size: number;
  private readonly bitRev: Uint32Array;
  private readonly cosTable: Float64Array;
  private readonly sinTable: Float64Array;
  private readonly norm: number;

  constructor(size: number) {
    if (size < 4 || (size & (size - 1)) !== 0) {
      throw new Error('FFT size must be a power of two >= 4');
    }
    this.size = size;
    this.norm = Math.sqrt(1.0 / size);
    const bits = Math.round(Math.log2(size));
    this.bitRev = new Uint32Array(size);
    for (let i = 0; i < size; i++) {
      let r = 0;
      for (let b = 0; b < bits; b++) {
        r = (r << 1) | ((i >> b) & 1);
      }
      this.bitRev[i] = r;
    }
    const half = size >> 1;
    this.cosTable = new Float64Array(half);
    this.sinTable = new Float64Array(half);
    // Positive (+j) exponent convention matching upstream Java fftr & Apple vDSP_DFT .INVERSE
    for (let i = 0; i < half; i++) {
      const angle = (2.0 * Math.PI * i) / size;
      this.cosTable[i] = Math.cos(angle);
      this.sinTable[i] = Math.sin(angle);
    }
  }

  /** In-place complex DFT with input scaled by 1/sqrt(N) and imaginary input assumed zero. */
  forward(real: Float64Array, imag: Float64Array, zeroImagInput = true): void {
    const n = this.size;
    const norm = this.norm;
    const rev = this.bitRev;
    for (let i = 0; i < n; i++) {
      const j = rev[i];
      if (j > i) {
        const tr = real[i];
        real[i] = real[j];
        real[j] = tr;
        if (!zeroImagInput) {
          const ti = imag[i];
          imag[i] = imag[j];
          imag[j] = ti;
        }
      }
    }
    if (zeroImagInput) {
      for (let i = 0; i < n; i++) {
        real[i] *= norm;
        imag[i] = 0.0;
      }
    }

    const cosT = this.cosTable;
    const sinT = this.sinTable;
    for (let size = 2; size <= n; size <<= 1) {
      const halfSize = size >> 1;
      const step = n / size;
      for (let i = 0; i < n; i += size) {
        for (let j = i, k = 0; j < i + halfSize; j++, k += step) {
          const l = j + halfSize;
          const c = cosT[k];
          const s = sinT[k];
          const tr = real[l] * c - imag[l] * s;
          const ti = real[l] * s + imag[l] * c;
          real[l] = real[j] - tr;
          imag[l] = imag[j] - ti;
          real[j] += tr;
          imag[j] += ti;
        }
      }
    }
  }
}
