// SPDX-License-Identifier: GPL-3.0-only
// Accelerated double-precision complex FFT using Accelerate vDSP_DFT matching upstream Tuner.fftr

import Foundation
import Accelerate

/// Accelerated forward FFT matching upstream `Tuner.fftr` (positive-exponent kernel, 1/sqrt(N) input scaling).
public final class RealFFT {
    public let size: Int
    private var setup: vDSP_DFT_SetupD?
    private var inputReal: [Double]
    private var inputImag: [Double]
    private var outputReal: [Double]
    private var outputImag: [Double]

    public init(size: Int) {
        precondition(size >= 4 && (size & (size - 1)) == 0, "FFT size must be a power of two >= 4")
        self.size = size
        // Upstream Java `fftr` uses a +j exponent DFT kernel (inverse sign convention).
        // vDSP_DFT_ExecuteD does not apply 1/N scaling, so .INVERSE matches upstream `fftr` exactly.
        self.setup = vDSP_DFT_zop_CreateSetupD(nil, vDSP_Length(size), vDSP_DFT_Direction.INVERSE)
        self.inputReal = [Double](repeating: 0.0, count: size)
        self.inputImag = [Double](repeating: 0.0, count: size)
        self.outputReal = [Double](repeating: 0.0, count: size)
        self.outputImag = [Double](repeating: 0.0, count: size)
    }

    deinit {
        if let setup = setup {
            vDSP_DFT_DestroySetupD(setup)
        }
    }

    /// Perform double-precision complex FFT matching upstream `fftr(Complex a)` layout and 1/sqrt(N) normalization.
    /// Input is `real[0..<size]` (imaginary assumed 0); output overwrites `real` and `imag`.
    public func forward(real: inout [Double], imag: inout [Double]) {
        guard let setup = setup else { return }
        let n = size
        let norm = sqrt(1.0 / Double(n))

        for i in 0..<n {
            inputReal[i] = real[i] * norm
            inputImag[i] = 0.0
        }

        inputReal.withUnsafeBufferPointer { inR in
            inputImag.withUnsafeBufferPointer { inI in
                outputReal.withUnsafeMutableBufferPointer { outR in
                    outputImag.withUnsafeMutableBufferPointer { outI in
                        if let inRPtr = inR.baseAddress,
                           let inIPtr = inI.baseAddress,
                           let outRPtr = outR.baseAddress,
                           let outIPtr = outI.baseAddress {
                            vDSP_DFT_ExecuteD(setup, inRPtr, inIPtr, outRPtr, outIPtr)
                        }
                    }
                }
            }
        }

        for k in 0..<n {
            real[k] = outputReal[k]
            imag[k] = outputImag[k]
        }
    }
}
