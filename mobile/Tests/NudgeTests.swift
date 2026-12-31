import XCTest
@testable import PosturePal

final class NudgeTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Brussels")!
        return c
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    private func times(_ n: Int, _ now: Date, _ s: NudgeSettings) -> [Date] {
        NudgePlan.next(n, after: now, settings: s, calendar: calendar).map(\.date)
    }
    private var hourly: NudgeSettings {
        var s = NudgeSettings(); s.startMinute = 9 * 60; s.endMinute = 12 * 60; s.interval = 60; return s
    }

    func testFirstNudgeIsOneIntervalAfterTheStartAndWeekendsAreFree() {
        // Friday 8 January 2027
        XCTAssertEqual(times(4, date(2027, 1, 8, 8), hourly),
                       [date(2027, 1, 8, 10), date(2027, 1, 8, 11), date(2027, 1, 8, 12), date(2027, 1, 11, 10)])
    }
    func testANudgeAtThisVeryMomentIsNotPlannedAgain() {
        XCTAssertEqual(times(1, date(2027, 1, 8, 10), hourly), [date(2027, 1, 8, 11)])
    }
    func testPauseSkipsNudges() {
        var s = hourly
        PauseRequest.hour.apply(to: &s, now: date(2027, 1, 8, 9, 30), calendar: calendar)
        XCTAssertEqual(times(1, date(2027, 1, 8, 9, 30), s), [date(2027, 1, 8, 11)])
        PauseRequest.tomorrow.apply(to: &s, now: date(2027, 1, 8, 9, 30), calendar: calendar)
        XCTAssertEqual(times(1, date(2027, 1, 8, 9, 30), s), [date(2027, 1, 11, 10)])
        PauseRequest.resume.apply(to: &s)
        XCTAssertEqual(times(1, date(2027, 1, 8, 9, 30), s), [date(2027, 1, 8, 10)])
    }
    func testNothingWhenOffOrImpossible() {
        var s = hourly; s.enabled = false
        XCTAssertTrue(times(5, date(2027, 1, 8), s).isEmpty)
        s = hourly; s.weekdays = []
        XCTAssertTrue(times(5, date(2027, 1, 8), s).isEmpty)
        s = hourly; s.endMinute = s.startMinute
        XCTAssertTrue(times(5, date(2027, 1, 8), s).isEmpty)
    }
    func testClockChangeKeepsTheTimeOfDay() {
        var s = hourly; s.weekdays = Set(1...7)
        // Belgium moves the clock on Sunday 28 March 2027
        XCTAssertEqual(times(4, date(2027, 3, 27, 12), s).first, date(2027, 3, 28, 10))
    }
    func testRandomUsesEveryCharacter() {
        XCTAssertEqual(Set((0..<8).map { Pal.resolve(Pal.random, turn: $0) }), Set(Pal.names))
        XCTAssertEqual(Pal.resolve("gone", turn: 3), "bear")
    }
    @MainActor func testEveryCharacterLoads() {
        for name in Pal.names {
            let pal = Pal.load(name)
            XCTAssertNotNil(pal, name)
            XCTAssertNotNil(Pal.heroURL(name))
            for p in stride(from: 0.0, through: 1.0, by: 0.05) { XCTAssertFalse(pal?.layers(at: p).isEmpty ?? true) }
        }
    }
}
