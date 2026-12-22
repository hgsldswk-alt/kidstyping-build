import Foundation
import XCTest
@testable import WorksheetKit

final class WorksheetWeekTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return c
    }

    private func date(_ day: Int, month: Int = 3) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }

    private func list(_ text: String) throws -> WorksheetSession {
        WorksheetSession(try WorksheetDraft(paste: text, kind: .typing).confirmed())
    }

    func testSevenLocalDatesAcrossClockChangesExcludeFutureAndDayEight() throws {
        var session = try list("one\ntwo\nthree\nfour")
        try session.answer("one", now: date(3), calendar: calendar)
        try session.answer("two", now: date(4), calendar: calendar)
        try session.answer("three", now: date(10), calendar: calendar)
        try session.answer("four", now: date(11), calendar: calendar)
        let week = session.week(ending: date(10), calendar: calendar)
        XCTAssertEqual(week.map { calendar.component(.day, from: $0.day) }, [10,9,8,7,6,5,4])
        XCTAssertEqual(week.map(\.attempts), [1,0,0,0,0,0,1])
        XCTAssertNil(week[2].percent)
        XCTAssertNil(week[0].charactersPerMinute)
        let autumn = session.week(ending: date(3, month: 11), calendar: calendar)
        XCTAssertEqual(autumn.map { calendar.component(.day, from: $0.day) }, [3,2,1,31,30,29,28])
        XCTAssertTrue(autumn.allSatisfy { $0.attempts == 0 })
    }

    func testWeightedSpeedAndHintCountsSurviveSave() throws {
        var session = try list("red\nblue\ngreen\npink")
        try session.answer("red", now: date(9), calendar: calendar, elapsedSeconds: 3)
        try session.answer("oops", now: date(9), calendar: calendar, elapsedSeconds: 9)
        _ = try session.requestHint()
        try session.answer("green", now: date(9), calendar: calendar, elapsedSeconds: 3)
        try session.answer("pink", now: date(9), calendar: calendar)
        let raw = try JSONEncoder().encode(session)
        XCTAssertFalse(String(decoding: raw, as: UTF8.self).contains("oops"))
        let restored = try JSONDecoder().decode(WorksheetSession.self, from: raw)
        try restored.validate()
        let day = try XCTUnwrap(restored.week(ending: date(9), calendar: calendar).first)
        XCTAssertEqual(day.attempts, 4)
        XCTAssertEqual(day.independent, 2)
        XCTAssertEqual(day.correct, 3)
        XCTAssertEqual(day.hinted, 1)
        XCTAssertEqual(day.measured, 2)
        XCTAssertEqual(day.percent, 75)
        XCTAssertEqual(day.charactersPerMinute, 35)
        XCTAssertEqual(restored.needsPractice, ["blue","green"])
    }

    func testInvalidTimeAndEmptyWeekNeverInventSpeed() throws {
        var session = try list("one\ntwo\nthree\nfour")
        XCTAssertTrue(session.week(ending: date(9), calendar: calendar).allSatisfy {
            $0.percent == nil && $0.charactersPerMinute == nil
        })
        for time in [0.0, -1.0, Double.infinity, Double.nan] {
            try session.answer("no", now: date(9), calendar: calendar, elapsedSeconds: time)
        }
        let day = try XCTUnwrap(session.week(ending: date(9), calendar: calendar).first)
        XCTAssertEqual(day.percent, 0)
        XCTAssertEqual(day.measured, 0)
        XCTAssertNil(day.charactersPerMinute)
        XCTAssertNoThrow(try JSONEncoder().encode(session))
    }

    func testReplaysCountOnTheirOwnDayButDoNotDismissScheduledReview() throws {
        var session = try list("red")
        try session.answer("no", now: date(7), calendar: calendar)
        XCTAssertTrue(session.startFullPractice())
        try session.answer("red", now: date(8), calendar: calendar, elapsedSeconds: 3)
        XCTAssertEqual(session.needsPractice, ["red"])
        session.startReview(now: date(9), calendar: calendar)
        try session.answer("red", now: date(9), calendar: calendar, elapsedSeconds: 6)
        XCTAssertEqual(session.needsPractice, [])
        let days = session.week(ending: date(9), calendar: calendar)
        XCTAssertEqual(days.prefix(3).map(\.independent), [1,1,0])
        XCTAssertEqual(days[0].charactersPerMinute, 30)
        XCTAssertEqual(days[1].charactersPerMinute, 60)
        XCTAssertNil(days[2].charactersPerMinute)
    }
}
