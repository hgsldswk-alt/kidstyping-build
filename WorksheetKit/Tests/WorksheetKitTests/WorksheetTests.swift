import Foundation
import XCTest
@testable import WorksheetKit

final class WorksheetTests: XCTestCase {
    private let today = Date(timeIntervalSince1970: 1_799_820_000)
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }

    func testOrdinaryWorksheetWithoutCodeRequiresReview() throws {
        var draft = try WorksheetDraft(paste: "１． 山（やま）\r\n2、空 ソラ\r\n\n3. 学校\n4. 山 やま", kind: .reading)
        XCTAssertEqual(draft.rows.map(\.line), [1,2,4,5])
        XCTAssertEqual(draft.problems(), [4: .missingAnswer, 5: .duplicate(1)])
        XCTAssertThrowsError(try draft.confirmed())
        draft.rows[2].answer = "がっこう"
        draft.rows[3].selected = false
        XCTAssertTrue(draft.problems().isEmpty)
        var session = WorksheetSession(try draft.confirmed())
        XCTAssertEqual(session.prompt, "山")
        XCTAssertTrue(try session.answer("ヤマ", now: today))
        XCTAssertTrue(try session.answer("そら", now: today))
        XCTAssertTrue(try session.answer("がっこう", now: today))
        XCTAssertNil(session.prompt)
        XCTAssertEqual(session.independentCorrect, 3)
    }

    func testPreserveExtraCellsAmbiguousReadingsAndManualCorrections() throws {
        var draft = try WorksheetDraft(paste: "1\t生\tせい\n2\t生\tなま\n3\t青\tあお\t要確認\n4\t花\thana", kind: .reading)
        XCTAssertEqual(draft.problems(), [2: .ambiguousPrompt(1), 3: .tooManyColumns, 4: .invalidReading])
        XCTAssertEqual(draft.rows[2].extraColumns, ["要確認"])
        draft.rows[1].cue = "生（食べ物）"
        draft.rows[2].extraColumns = []
        draft.rows[3].answer = "はな"
        XCTAssertEqual(try draft.confirmed().items.count, 4)
    }

    func testSpellingDoesNotShowTheAnswerAsItsOwnClue() throws {
        var draft = try WorksheetDraft(paste: "apple\nBook\tbook\nfruit with yellow peel\tbanana", kind: .spelling)
        XCTAssertEqual(draft.problems(), [1: .missingClue, 2: .missingClue])
        draft.rows[0].cue = "リンゴ"
        draft.rows[1].cue = "本"
        var session = WorksheetSession(try draft.confirmed())
        XCTAssertEqual(session.prompt, "リンゴ")
        XCTAssertTrue(try session.answer(" APPLE ", now: today))
        XCTAssertThrowsError(try session.answer("   ", now: today))
        XCTAssertEqual(session.prompt, "本")
    }

    func testResumeHintAndReviewOnlyWeakWordsOnNextCalendarDay() throws {
        let draft = try WorksheetDraft(paste: "赤\tred\n青\tblue\n緑\tgreen", kind: .spelling)
        var session = WorksheetSession(try draft.confirmed())
        let day = cal.startOfDay(for: today)
        let late = day.addingTimeInterval(86399)
        let tomorrow = late.addingTimeInterval(2)
        XCTAssertTrue(try session.answer("red", now: late, calendar: cal))
        XCTAssertFalse(try session.answer("bleu", now: late, calendar: cal))
        XCTAssertEqual(try session.requestHint(), "g")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try session.save(to: url)
        let data = try String(contentsOf: url, encoding: .utf8)
        XCTAssertFalse(data.contains("bleu"))
        var restored = try WorksheetSession.load(from: url)
        XCTAssertEqual(restored, session)
        XCTAssertEqual(restored.prompt, "緑")
        XCTAssertTrue(try restored.answer("green", now: late, calendar: cal))
        XCTAssertEqual(restored.independentCorrect, 1)
        XCTAssertEqual(restored.needsPractice, ["青","緑"])
        restored.startReview(now: late, calendar: cal)
        XCTAssertNil(restored.prompt)
        restored.startReview(now: tomorrow, calendar: cal)
        XCTAssertEqual(restored.prompt, "緑")
        XCTAssertEqual(restored.roundTotal, 2)
        XCTAssertTrue(try restored.answer("green", now: tomorrow, calendar: cal))
        restored.startReview(now: tomorrow, calendar: cal)
        XCTAssertEqual(restored.prompt, "青")
        XCTAssertTrue(try restored.answer("blue", now: tomorrow, calendar: cal))
        XCTAssertTrue(restored.needsPractice.isEmpty)
        restored.startReview(now: tomorrow.addingTimeInterval(86400), calendar: cal)
        XCTAssertNil(restored.prompt)
    }

    func testTypingPreservesWholeWordsAndFailsClosedOnEmptyOrLargePaste() throws {
        let input = try WorksheetDraft(paste: "1. ice cream\n2. don't", kind: .typing)
        XCTAssertEqual(input.rows.map(\.cue), ["ice cream","don't"])
        XCTAssertThrowsError(try WorksheetDraft(paste: "\t\n", kind: .typing))
        XCTAssertThrowsError(try WorksheetDraft(paste: String(repeating: "word\n", count: 501), kind: .typing))
        XCTAssertThrowsError(try WorksheetDraft(paste: String(repeating: "a", count: 131073), kind: .typing))
        var empty = input
        for i in empty.rows.indices { empty.rows[i].selected = false }
        XCTAssertThrowsError(try empty.confirmed())
    }

    func testInvalidFileCannotExposeMissingRow() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let draft = try WorksheetDraft(paste: "work", kind: .typing)
        let session = WorksheetSession(try draft.confirmed())
        var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(session)) as? [String: Any])
        json["pending"] = [22]
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        XCTAssertThrowsError(try WorksheetSession.load(from: url))
    }
}
