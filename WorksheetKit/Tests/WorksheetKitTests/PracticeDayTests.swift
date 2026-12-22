import Foundation
import XCTest
@testable import WorksheetKit

final class PracticeDayTests: XCTestCase {
    private func calendar(_ name: String) throws -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = try XCTUnwrap(TimeZone(identifier: name))
        return c
    }

    private func simulate(origin: String, destination: String) throws {
        let from = try calendar(origin), to = try calendar(destination)
        let noon = try XCTUnwrap(from.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12)))
        let tomorrow = try XCTUnwrap(to.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 0, minute: 1)))
        var list = WorksheetSession(try WorksheetDraft(paste: "red", kind: .typing).confirmed())
        try list.answer("wrong", now: noon, calendar: from)
        let raw = try JSONEncoder().encode(list)
        var reopened = try JSONDecoder().decode(WorksheetSession.self, from: raw)
        try reopened.validate()
        XCTAssertEqual(reopened.week(ending: noon, calendar: to).map(\.attempts), [1,0,0,0,0,0,0])
        reopened.startReview(now: noon, calendar: to)
        XCTAssertNil(reopened.prompt)
        XCTAssertEqual(reopened.needsPractice, ["red"])
        XCTAssertEqual(reopened.week(ending: tomorrow, calendar: to).map(\.attempts), [0,1,0,0,0,0,0])
        reopened.startReview(now: tomorrow, calendar: to)
        XCTAssertEqual(reopened.prompt, "red")
        try reopened.answer("red", now: tomorrow, calendar: to)
        XCTAssertTrue(reopened.needsPractice.isEmpty)
        XCTAssertEqual(reopened.week(ending: tomorrow, calendar: to).map(\.attempts), [1,1,0,0,0,0,0])
    }

    func testTokyoToShanghaiDoesNotOpenSameDayReview() throws {
        try simulate(origin: "Asia/Tokyo", destination: "Asia/Shanghai")
    }

    func testShanghaiToTokyoReviewStartsAtLocalMidnightAfterReopen() throws {
        try simulate(origin: "Asia/Shanghai", destination: "Asia/Tokyo")
    }

    func testOldAttemptKeepsOriginalDateAndDoesNotAcquireAGuessedZone() throws {
        let tokyo = try calendar("Asia/Tokyo")
        let noon = try XCTUnwrap(tokyo.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12)))
        var list = WorksheetSession(try WorksheetDraft(paste: "red", kind: .typing).confirmed())
        try list.answer("wrong", now: noon, calendar: tokyo)
        var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(list)) as? [String: Any])
        var results = try XCTUnwrap(doc["results"] as? [[String: Any]])
        XCTAssertNotNil(results[0].removeValue(forKey: "practiceDay"))
        doc["results"] = results
        var old = try JSONDecoder().decode(WorksheetSession.self, from: JSONSerialization.data(withJSONObject: doc))
        try old.validate()
        XCTAssertNil(old.results[0].practiceDay)
        XCTAssertEqual(old.results[0].day, list.results[0].day)
        XCTAssertEqual(old.week(ending: noon, calendar: tokyo)[0].attempts, 1)
        old.startReview(now: noon, calendar: tokyo)
        XCTAssertNil(old.prompt)
        old.startReview(now: noon.addingTimeInterval(86400), calendar: tokyo)
        try old.answer("red", now: noon.addingTimeInterval(86400), calendar: tokyo)
        let reopened = try JSONDecoder().decode(WorksheetSession.self, from: JSONEncoder().encode(old))
        XCTAssertNil(reopened.results[0].practiceDay)
        XCTAssertEqual(reopened.results[0].day, list.results[0].day)
        XCTAssertNotNil(reopened.results[1].practiceDay)
    }
}
