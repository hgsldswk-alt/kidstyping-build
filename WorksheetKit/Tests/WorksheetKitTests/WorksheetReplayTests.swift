import Foundation
import XCTest
@testable import WorksheetKit

final class WorksheetReplayTests: XCTestCase {
    private let day = Date(timeIntervalSince1970: 1_799_820_000)
    private var tomorrow: Date { day.addingTimeInterval(86_400) }
    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }

    private func twoWords() throws -> WorksheetSession {
        let draft = try WorksheetDraft(paste: "赤\tred\n青\tblue", kind: .spelling)
        return WorksheetSession(try draft.confirmed())
    }

    private func reopen(_ session: WorksheetSession) throws -> WorksheetSession {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try session.save(to: file)
        let restored = try WorksheetSession.load(from: file)
        XCTAssertEqual(restored, session)
        return restored
    }

    func testPerfectListReopensNextDayAndCanBePractisedAgain() throws {
        var s = try twoWords()
        try s.answer("red", now: day, calendar: tokyo)
        try s.answer("blue", now: day, calendar: tokyo)
        XCTAssertEqual(s.roundIndependentCorrect, 2)
        let oldResults = s.results
        s = try reopen(s)
        s.startReview(now: tomorrow, calendar: tokyo)
        XCTAssertNil(s.prompt)
        XCTAssertTrue(s.startFullPractice())
        XCTAssertEqual(s.prompt, "赤")
        XCTAssertEqual(s.results, oldResults)
        XCTAssertEqual(s.roundAnswered, 0)
        XCTAssertEqual(s.roundIndependentCorrect, 0)
        XCTAssertEqual(s.independentCorrect, 2)
        try s.answer("red", now: tomorrow, calendar: tokyo)
        s = try reopen(s)
        XCTAssertEqual(s.prompt, "青")
        XCTAssertEqual(s.roundAnswered, 1)
        XCTAssertEqual(s.roundIndependentCorrect, 1)
        XCTAssertEqual(s.independentCorrect, 3)
        let mid = s
        XCTAssertFalse(s.startFullPractice())
        s.startReview(now: tomorrow, calendar: tokyo)
        XCTAssertEqual(s, mid)
        try s.answer("blue", now: tomorrow, calendar: tokyo)
        XCTAssertEqual(s.roundIndependentCorrect, 2)
        XCTAssertEqual(s.independentCorrect, 4)
        XCTAssertTrue(s.needsPractice.isEmpty)
    }

    func testSameDayReplayAndNextDayReplayKeepOriginalDueWord() throws {
        var s = try twoWords()
        try s.answer("bad", now: day, calendar: tokyo)
        try s.answer("blue", now: day, calendar: tokyo)
        XCTAssertTrue(s.startFullPractice())
        try s.answer("red", now: day, calendar: tokyo)
        s = try reopen(s)
        try s.answer("blue", now: day, calendar: tokyo)
        s.startReview(now: day, calendar: tokyo)
        XCTAssertNil(s.prompt)
        XCTAssertEqual(s.needsPractice, ["赤"])
        XCTAssertTrue(s.startFullPractice())
        try s.answer("bad", now: tomorrow, calendar: tokyo)
        try s.answer("blue", now: tomorrow, calendar: tokyo)
        s = try reopen(s)
        s.startReview(now: tomorrow, calendar: tokyo)
        XCTAssertEqual(s.pending, [0])
        XCTAssertEqual(s.roundTotal, 1)
        XCTAssertFalse(s.startFullPractice())
        try s.answer("red", now: tomorrow, calendar: tokyo)
        XCTAssertTrue(s.needsPractice.isEmpty)
        XCTAssertEqual(s.roundIndependentCorrect, 1)
        XCTAssertEqual(s.independentCorrect, 5)
        XCTAssertEqual(s.results.count, 7)
        XCTAssertTrue(s.startFullPractice())
        XCTAssertEqual(s.roundTotal, 2)
        XCTAssertEqual(s.pending, [0,1])
    }

    func testHintDuringReplaySurvivesRestartAndCreatesNewReview() throws {
        var s = try twoWords()
        try s.answer("red", now: day, calendar: tokyo)
        try s.answer("blue", now: day, calendar: tokyo)
        XCTAssertTrue(s.startFullPractice())
        try s.answer("red", now: day, calendar: tokyo)
        XCTAssertEqual(try s.requestHint(), "b")
        s = try reopen(s)
        XCTAssertTrue(s.hintShown)
        XCTAssertFalse(s.startFullPractice())
        try s.answer("blue", now: day, calendar: tokyo)
        XCTAssertEqual(s.roundIndependentCorrect, 1)
        XCTAssertEqual(s.independentCorrect, 3)
        s.startReview(now: tomorrow, calendar: tokyo)
        XCTAssertEqual(s.pending, [1])
        try s.answer("wrong", now: tomorrow, calendar: tokyo)
        s.startReview(now: tomorrow, calendar: tokyo)
        XCTAssertNil(s.prompt)
        s.startReview(now: tomorrow.addingTimeInterval(86_400), calendar: tokyo)
        XCTAssertEqual(s.pending, [1])
    }

    func testOldSaveWithoutReplayMetadataKeepsHistoryAndBadCountsFailClosed() throws {
        var s = try twoWords()
        try s.answer("bad", now: day, calendar: tokyo)
        try s.answer("blue", now: day, calendar: tokyo)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try s.save(to: file)
        let old = try String(contentsOf: file, encoding: .utf8)
        XCTAssertFalse(old.contains("replaying"))
        XCTAssertFalse(old.contains("fromReplay"))
        var restored = try WorksheetSession.load(from: file)
        XCTAssertEqual(restored.independentCorrect, 1)
        XCTAssertEqual(restored.needsPractice, ["赤"])
        restored.startReview(now: tomorrow, calendar: tokyo)
        XCTAssertEqual(restored.pending, [0])
        var invalid = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(old.utf8)) as? [String: Any])
        invalid["results"] = [String]()
        try JSONSerialization.data(withJSONObject: invalid).write(to: file)
        XCTAssertThrowsError(try WorksheetSession.load(from: file))
    }

    func testSamePasteResumesMidRoundAndRestartsFinishedWithoutClearingResults() throws {
        var s = try twoWords()
        let same = try WorksheetDraft(paste: "1. 赤\tＲＥＤ\n2. 青\tblue  ", kind: .spelling).confirmed()
        try s.answer("wrong", now: day, calendar: tokyo)
        _ = try s.requestHint()
        let saved = try reopen(s)
        let resumed = try XCTUnwrap(saved.resumingSameList(same))
        XCTAssertEqual(resumed, saved)
        XCTAssertEqual(resumed.prompt, "青")
        XCTAssertTrue(resumed.hintShown)
        try s.answer("blue", now: day, calendar: tokyo)
        let replay = try XCTUnwrap(s.resumingSameList(same))
        XCTAssertEqual(replay.results, s.results)
        XCTAssertEqual(replay.pending, [0,1])
        XCTAssertEqual(replay.needsPractice, ["赤","青"])
        XCTAssertEqual(replay.roundAnswered, 0)
        XCTAssertTrue(s.pending.isEmpty)
    }

    func testChangedClueAnswerOrderOrExerciseCannotReuseIndices() throws {
        let s = try twoWords()
        for text in ["赤い\tred\n青\tblue", "赤\tpink\n青\tblue", "青\tblue\n赤\tred", "赤\tred"] {
            let other = try WorksheetDraft(paste: text, kind: .spelling).confirmed()
            XCTAssertNil(s.resumingSameList(other))
        }
        let typing = try WorksheetDraft(paste: "赤\tred\n青\tblue", kind: .typing).confirmed()
        XCTAssertNil(s.resumingSameList(typing))
    }
}
