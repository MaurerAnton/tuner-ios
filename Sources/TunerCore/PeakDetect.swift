// SPDX-License-Identifier: GPL-3.0-only
// Ported from org.billthefarmer.tuner.PeakDetect (MIT License, 2019 Leandro Cesar, 2021 Marco Vinicio Alban-Paccha)

import Foundation

public final class PeakDetect {
    public static let defaultLag = 32
    public static let defaultThreshold = 2
    public static let defaultInfluence = 0.5
    public static let defaultEpsilon = 0.01

    public private(set) var index: Int = 0
    public private(set) var lag: Int = PeakDetect.defaultLag
    public private(set) var threshold: Int = PeakDetect.defaultThreshold
    public private(set) var influence: Double = PeakDetect.defaultInfluence
    public let epsilon: Double = PeakDetect.defaultEpsilon
    public private(set) var peak: Int = 0

    public private(set) var data: [Double] = []
    public private(set) var avg: [Double] = []
    public private(set) var std: [Double] = []

    public init() {
        begin()
    }

    public func begin() {
        begin(lag: PeakDetect.defaultLag, threshold: PeakDetect.defaultThreshold, influence: PeakDetect.defaultInfluence)
    }

    public func begin(lag: Int, threshold: Int, influence: Double) {
        self.index = 0
        self.lag = max(1, lag)
        self.threshold = threshold
        self.influence = influence
        self.peak = 0
        self.data = [Double](repeating: 0.0, count: self.lag)
        self.avg = [Double](repeating: 0.0, count: self.lag)
        self.std = [Double](repeating: 0.0, count: self.lag)
    }

    public func add(_ newSample: Double) {
        peak = 0
        let i = index % lag
        let j = (index + 1) % lag
        let deviation = newSample - avg[i]
        if deviation > Double(threshold) * std[i] {
            data[j] = influence * newSample + (1.0 - influence) * data[i]
            peak = 1
        } else if deviation < -Double(threshold) * std[i] {
            data[j] = influence * newSample + (1.0 - influence) * data[i]
            peak = -1
        } else {
            data[j] = newSample
        }
        avg[j] = getAvg(start: j, len: lag)
        std[j] = getStd(start: j, len: lag)
        index += 1
        if index >= 16383 {
            index = lag + j
        }
    }

    public func getFilt() -> Double {
        let i = index % lag
        return avg[i]
    }

    public func getPeak() -> Int {
        peak
    }

    public func getAvg(start: Int, len: Int) -> Double {
        var x = 0.0
        for i in 0..<len {
            x += data[(start + i) % lag]
        }
        return x / Double(len)
    }

    public func getPoint(start: Int, len: Int) -> Double {
        var xi = 0.0
        for i in 0..<len {
            let v = data[(start + i) % lag]
            xi += v * v
        }
        return xi / Double(len)
    }

    public func getStd(start: Int, len: Int) -> Double {
        let x1 = getAvg(start: start, len: len)
        let x2 = getPoint(start: start, len: len)
        let pwrx1 = x1 * x1
        let variance = x2 - pwrx1
        if variance > -epsilon && variance < epsilon {
            return 0.0
        }
        return sqrt(max(0.0, variance))
    }
}
