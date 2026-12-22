import Foundation
import XCTest
@testable import WorksheetKit

final class WorksheetLibraryTests: XCTestCase {
    private let day = Date(timeIntervalSince1970: 1_700_000_000)
    private var tomorrow: Date { day.addingTimeInterval(86_400) }
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 9 * 3_600)!
        return c
    }

    private func fresh() throws -> WorksheetLibrary {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return WorksheetLibrary(directory: url)
    }

    private func deck() throws -> WorksheetSession {
        WorksheetSession(try WorksheetDraft(paste: "red\nblue", kind: .typing).confirmed())
    }

    func testTwoProfilesWithSameTitleKeepSeparateReviewsAndHalfFinishedList() throws {
        let lib = try fresh()
        let a = try lib.addChild("Aki"), b = try lib.addChild("Ren")
        let a1 = try lib.addList("Week", to: a.id), a2 = try lib.addList("Extra", to: a.id)
        let b1 = try lib.addList("Week", to: b.id)
        var first = try deck(), second = try deck(), extra = try deck()
        try first.answer("wrong", now: day, calendar: calendar)
        try first.answer("blue", now: day, calendar: calendar)
        try second.answer("red", now: day, calendar: calendar)
        _ = try second.requestHint()
        try second.answer("blue", now: day, calendar: calendar)
        try extra.answer("red", now: day, calendar: calendar)
        _ = try extra.requestHint()
        try lib.save(first, child: a.id, list: a1.id, replacing: nil)
        try lib.save(second, child: b.id, list: b1.id, replacing: nil)
        try lib.save(extra, child: a.id, list: a2.id, replacing: nil)
        let again = WorksheetLibrary(directory: lib.root)
        XCTAssertEqual(try again.children().map(\.lists), [[a1, a2], [b1]])
        var left = try XCTUnwrap(again.load(child: a.id, list: a1.id))
        var right = try XCTUnwrap(again.load(child: b.id, list: b1.id))
        XCTAssertEqual(left.needsPractice, ["red"])
        XCTAssertEqual(right.needsPractice, ["blue"])
        left.startReview(now: tomorrow, calendar: calendar)
        right.startReview(now: tomorrow, calendar: calendar)
        XCTAssertEqual(left.prompt, "red")
        XCTAssertEqual(right.prompt, "blue")
        try left.answer("red", now: tomorrow, calendar: calendar)
        try again.save(left, child: a.id, list: a1.id, replacing: first)
        XCTAssertEqual(try lib.load(child: a.id, list: a1.id)?.needsPractice, [])
        XCTAssertEqual(try lib.load(child: b.id, list: b1.id), second)
        var resumed = try XCTUnwrap(lib.load(child: a.id, list: a2.id))
        XCTAssertEqual(resumed.prompt, "blue")
        XCTAssertTrue(resumed.hintShown)
        try resumed.answer("blue", now: tomorrow, calendar: calendar)
        XCTAssertEqual(resumed.independentCorrect, 1)
        XCTAssertEqual(resumed.results.count, 2)
    }

    func testNoCrossWritesOrImplicitCreation() throws {
        let lib = try fresh(), a = try lib.addChild("Aki"), b = try lib.addChild("Ren")
        let list = try lib.addList("A/B", to: a.id)
        let file = lib.documentURL(child: a.id, list: list.id)
        XCTAssertEqual(file.lastPathComponent, list.id.uuidString + ".json")
        XCTAssertEqual(file.deletingLastPathComponent().lastPathComponent, a.id.uuidString)
        let before = try Data(contentsOf: file)
        let initial = try deck()
        XCTAssertThrowsError(try lib.load(child: b.id, list: list.id))
        XCTAssertThrowsError(try lib.save(initial, child: b.id, list: list.id, replacing: nil))
        XCTAssertFalse(FileManager.default.fileExists(atPath: lib.documentURL(child: b.id, list: list.id).path))
        XCTAssertNil(try lib.load(child: a.id, list: list.id))
        XCTAssertEqual(try Data(contentsOf: file), before)
    }

    func testRejectDuplicateNamesAfterNormalization() throws {
        let lib = try fresh(), child = try lib.addChild("  Ａki  ")
        XCTAssertEqual(child.nickname, "Aki")
        XCTAssertThrowsError(try lib.addChild("aKI"))
        XCTAssertThrowsError(try lib.addChild("  \n"))
        try lib.addList("Week  1", to: child.id)
        XCTAssertThrowsError(try lib.addList(" week\t1 ", to: child.id))
        XCTAssertThrowsError(try lib.addList(String(repeating: "あ", count: 49), to: child.id))
        XCTAssertEqual(try lib.children().first?.lists.count, 1)
    }

    func testStaleWindowCannotUndoAnAnswerOrHint() throws {
        let lib = try fresh(), child = try lib.addChild("Aki")
        let list = try lib.addList("Week", to: child.id)
        let staleWindow = WorksheetLibrary(directory: lib.root)
        let first = try deck()
        try lib.save(first, child: child.id, list: list.id, replacing: nil)
        var latest = first
        try latest.answer("red", now: day)
        _ = try latest.requestHint()
        try lib.save(latest, child: child.id, list: list.id, replacing: first)
        for expected in [first, nil] {
            XCTAssertThrowsError(try staleWindow.save(first, child: child.id, list: list.id, replacing: expected)) {
                XCTAssertEqual($0 as? WorksheetLibrary.Failure, .stale)
            }
        }
        XCTAssertEqual(try staleWindow.load(child: child.id, list: list.id), latest)
    }

    func testRejectCorruptSwappedAndMissingFilesWithoutRepairWrites() throws {
        let lib = try fresh(), a = try lib.addChild("Aki"), b = try lib.addChild("Ren")
        let one = try lib.addList("Week", to: a.id), two = try lib.addList("Week", to: b.id)
        let file = lib.documentURL(child: a.id, list: one.id)
        let other = lib.documentURL(child: b.id, list: two.id)
        let initial = try deck()
        try lib.save(initial, child: a.id, list: one.id, replacing: nil)
        try lib.save(initial, child: b.id, list: two.id, replacing: nil)
        let old = try Data(contentsOf: file), exchanged = try Data(contentsOf: other)
        let invalid = String(decoding: old, as: UTF8.self).replacingOccurrences(of: #""pending":[0,1]"#, with: #""pending":[1,1]"#)
        XCTAssertNotEqual(Data(invalid.utf8), old)
        for damaged in [Data("{".utf8), exchanged, Data(invalid.utf8)] {
            try damaged.write(to: file, options: .atomic)
            XCTAssertThrowsError(try lib.load(child: a.id, list: one.id))
            XCTAssertThrowsError(try lib.save(initial, child: a.id, list: one.id, replacing: nil))
            XCTAssertThrowsError(try lib.save(initial, child: a.id, list: one.id, replacing: initial))
            XCTAssertEqual(try Data(contentsOf: file), damaged)
            XCTAssertEqual(try lib.load(child: b.id, list: two.id), initial)
        }
        try FileManager.default.removeItem(at: file)
        XCTAssertThrowsError(try lib.load(child: a.id, list: one.id))
        XCTAssertThrowsError(try lib.save(initial, child: a.id, list: one.id, replacing: nil))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(try Data(contentsOf: other), exchanged)
    }

    func testMissingOrDamagedCatalogNeverReplacesExistingFiles() throws {
        let lib = try fresh(), a = try lib.addChild("Aki")
        let list = try lib.addList("Week", to: a.id)
        let file = lib.documentURL(child: a.id, list: list.id)
        let index = lib.root.appendingPathComponent("library.json")
        let original = try Data(contentsOf: index), before = try Data(contentsOf: file)
        let initial = try deck()
        for bytes in [Data("{".utf8), Data(#"{"version":1,"children":[]}"#.utf8), nil] {
            if let bytes { try bytes.write(to: index, options: .atomic) }
            else { try FileManager.default.removeItem(at: index) }
            XCTAssertThrowsError(try lib.children())
            XCTAssertThrowsError(try lib.addChild("New"))
            XCTAssertThrowsError(try lib.addList("New", to: a.id))
            XCTAssertThrowsError(try lib.save(initial, child: a.id, list: list.id, replacing: nil))
            XCTAssertEqual(try? Data(contentsOf: index), bytes)
            XCTAssertEqual(try Data(contentsOf: file), before)
        }
        try original.write(to: index, options: .atomic)
        XCTAssertEqual(try lib.children().first?.lists, [list])
    }
}
