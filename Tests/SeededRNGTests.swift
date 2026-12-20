import XCTest
@testable import Verge

final class SeededRNGTests: XCTestCase {
    func testDeterminismForSameSeed() {
        var first = SeededRNG(seed: 0xDEAD_BEEF_CAFE_BABE)
        var second = SeededRNG(seed: 0xDEAD_BEEF_CAFE_BABE)

        for _ in 0..<64 {
            XCTAssertEqual(first.next(), second.next())
        }

        XCTAssertEqual(first.int(in: 0...100), second.int(in: 0...100))
        XCTAssertEqual(first.int(in: -50..<50), second.int(in: -50..<50))
        XCTAssertEqual(first.double(in: 0.0...1.0), second.double(in: 0.0...1.0))
        XCTAssertEqual(first.cgFloat(in: -10.0...25.0), second.cgFloat(in: -10.0...25.0))
        XCTAssertEqual(first.bool(chance: 0.5), second.bool(chance: 0.5))
    }

    func testDivergenceForDifferentSeeds() {
        var first = SeededRNG(seed: 1)
        var second = SeededRNG(seed: 2)

        let seqA = (0..<16).map { _ in first.next() }
        let seqB = (0..<16).map { _ in second.next() }
        XCTAssertNotEqual(seqA, seqB)
    }

    func testIntClosedAndHalfOpenBounds() {
        var rng = SeededRNG(seed: 42)

        for _ in 0..<500 {
            let closed = rng.int(in: -7...13)
            XCTAssertGreaterThanOrEqual(closed, -7)
            XCTAssertLessThanOrEqual(closed, 13)

            let halfOpen = rng.int(in: 10..<20)
            XCTAssertGreaterThanOrEqual(halfOpen, 10)
            XCTAssertLessThan(halfOpen, 20)
        }

        XCTAssertEqual(rng.int(in: 5...5), 5)
        XCTAssertEqual(rng.int(in: 3..<4), 3)
    }

    func testCGFloatAndDoubleBounds() {
        var rng = SeededRNG(seed: 9_999)

        for _ in 0..<500 {
            let d = rng.double(in: -2.5...7.25)
            XCTAssertGreaterThanOrEqual(d, -2.5)
            XCTAssertLessThanOrEqual(d, 7.25)

            let f = rng.cgFloat(in: 12.0...48.5)
            XCTAssertGreaterThanOrEqual(f, 12.0)
            XCTAssertLessThanOrEqual(f, 48.5)
        }
    }

    func testBoolChanceExtremes() {
        var rng = SeededRNG(seed: 123_456)

        for _ in 0..<100 {
            XCTAssertFalse(rng.bool(chance: 0.0))
            XCTAssertFalse(rng.bool(chance: -0.5))
            XCTAssertTrue(rng.bool(chance: 1.0))
            XCTAssertTrue(rng.bool(chance: 1.5))
        }
    }

    func testElementFromEmptyAndNonEmpty() {
        var rng = SeededRNG(seed: 777)

        let empty: [String] = []
        XCTAssertNil(rng.element(from: empty))

        let items = ["alpha", "beta", "gamma", "delta"]
        for _ in 0..<100 {
            let picked = rng.element(from: items)
            XCTAssertNotNil(picked)
            XCTAssertTrue(items.contains(picked!))
        }

        XCTAssertEqual(rng.element(from: ["solo"]), "solo")
    }

    func testDailySeedStability() {
        let seedA = RunMode.dailySeed(for: "2026-12-20")
        let seedB = RunMode.dailySeed(for: "2026-12-20")
        let seedC = RunMode.dailySeed(for: "2026-12-21")

        XCTAssertEqual(seedA, seedB)
        XCTAssertNotEqual(seedA, seedC)
        XCTAssertEqual(RunMode.daily(dateKey: "2026-12-20").makeSeed(), seedA)
    }

    func testTodayDateKeyUTCFormat() throws {
        var components = DateComponents()
        components.year = 2026
        components.month = 3
        components.day = 5
        components.hour = 0
        components.minute = 30
        components.second = 0
        components.timeZone = TimeZone(secondsFromGMT: 0)
        let utcCalendar = Calendar(identifier: .gregorian)
        let date = try XCTUnwrap(utcCalendar.date(from: components))

        let key = RunMode.todayDateKey(date: date, calendar: utcCalendar)
        XCTAssertEqual(key, "2026-03-05")
        XCTAssertNotNil(
            key.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression),
            "Expected YYYY-MM-DD format, got \(key)"
        )

        // Confirm non-UTC calendar time zone is overridden to UTC.
        var plusEightCalendar = Calendar(identifier: .gregorian)
        plusEightCalendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let lateUTCDate = try XCTUnwrap(
            utcCalendar.date(from: DateComponents(
                timeZone: TimeZone(secondsFromGMT: 0),
                year: 2026,
                month: 12,
                day: 31,
                hour: 23,
                minute: 59
            ))
        )
        XCTAssertEqual(RunMode.todayDateKey(date: lateUTCDate, calendar: plusEightCalendar), "2026-12-31")
    }
}
