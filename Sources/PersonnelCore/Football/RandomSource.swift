import Foundation

/// SplitMix64. Persist the state with the career so reloading never rerolls a decision.
public struct RandomSource: Codable, Equatable {
    public private(set) var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xbf58476d1ce4e5b9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94d049bb133111eb
        return mixed ^ (mixed >> 31)
    }

    public mutating func unit() -> Double {
        Double(next() >> 11) / 9_007_199_254_740_992
    }

    public mutating func integer(_ range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(unit() * Double(range.count))
    }
}

func chance(_ value: Double) -> Double { min(0.98, max(0.02, value)) }
