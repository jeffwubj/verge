import CoreGraphics
import Foundation

/// Deterministic SplitMix64 pseudorandom number generator.
///
/// Pure Swift with zero external dependencies; produces identical sequences across
/// launches and architectures for a given 64-bit seed.
public struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed
    }

    /// Generates the next 64-bit pseudorandom value using SplitMix64.
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    public mutating func int(in range: ClosedRange<Int>) -> Int {
        Int.random(in: range, using: &self)
    }

    public mutating func int(in range: Range<Int>) -> Int {
        Int.random(in: range, using: &self)
    }

    public mutating func cgFloat(in range: ClosedRange<CGFloat>) -> CGFloat {
        CGFloat(double(in: Double(range.lowerBound)...Double(range.upperBound)))
    }

    public mutating func double(in range: ClosedRange<Double>) -> Double {
        Double.random(in: range, using: &self)
    }

    public mutating func bool(chance: Double) -> Bool {
        if chance <= 0 { return false }
        if chance >= 1 { return true }
        let unit = Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
        return unit < chance
    }

    public mutating func element<T>(from array: [T]) -> T? {
        guard !array.isEmpty else { return nil }
        return array[int(in: 0..<array.count)]
    }
}

/// Identifies whether a run uses a fresh random seed or a shared UTC daily seed.
public enum RunMode: Equatable, Identifiable {
    case endless
    case daily(dateKey: String)

    public var id: String {
        switch self {
        case .endless:
            return "endless"
        case .daily(let dateKey):
            return "daily:\(dateKey)"
        }
    }

    public var isDaily: Bool {
        if case .daily = self {
            return true
        }
        return false
    }

    public var displayName: String {
        switch self {
        case .endless:
            return "ENDLESS"
        case .daily:
            return "DAILY"
        }
    }

    /// Returns a `"YYYY-MM-DD"` key in UTC so every player shares the same daily challenge seed.
    public static func todayDateKey(
        date: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> String {
        var utcCalendar = calendar
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = utcCalendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", locale: Locale(identifier: "en_US_POSIX"), year, month, day)
    }

    /// Stable FNV-1a 64-bit hash converting a date key into a deterministic seed.
    public static func dailySeed(for dateKey: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        let prime: UInt64 = 0x0000_0100_0000_01B3
        for byte in dateKey.utf8 {
            hash ^= UInt64(byte)
            hash &*= prime
        }
        return hash
    }

    public func makeSeed() -> UInt64 {
        switch self {
        case .endless:
            return UInt64.random(in: UInt64.min...UInt64.max)
        case .daily(let dateKey):
            return Self.dailySeed(for: dateKey)
        }
    }
}
