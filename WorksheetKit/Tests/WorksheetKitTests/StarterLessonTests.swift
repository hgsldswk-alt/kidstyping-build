import Foundation
import XCTest
@testable import WorksheetKit

final class StarterLessonTests: XCTestCase {
    private func library() throws -> WorksheetLibrary {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: dir) }
        return WorksheetLibrary(directory: dir)
    }

    func testAllStarterItemsAndLanguagesArePlayable() throws {
        XCTAssertEqual(StarterCourse.choices(japanese: true).count, 3)
        XCTAssertEqual(StarterCourse.choices(japanese: false).count, 3)
        var keys = Set<String>()
        for course in StarterCourse.allCases {
            let lesson = StarterLesson(course)
            XCTAssertTrue(keys.insert(lesson.key).inserted)
            XCTAssertEqual(StarterLesson(key: lesson.key), lesson)
            var deck = WorksheetSession(try lesson.sheet())
            XCTAssertEqual(deck.roundTotal, 6)
            for row in lesson.rows {
                let parts = row.components(separatedBy: "\t")
                XCTAssertEqual(deck.prompt, parts.first)
                XCTAssertTrue(try deck.answer(try XCTUnwrap(parts.last), now: Date()))
            }
            XCTAssertEqual(deck.independentCorrect, 6)
            XCTAssertTrue(deck.needsPractice.isEmpty)
        }
        XCTAssertEqual(keys.count, 7)
        XCTAssertNil(StarterLesson(key: "v2.keys.all"))
    }

    func testOneTapStartAndRenamePreserveHalfFinishedProgress() throws {
        let lib = try library()
        let child = try lib.newLearner(japanese: false)
        let first = StarterLesson(.keys)
        let item = try lib.open(first, for: child.id)
        let old = try XCTUnwrap(lib.load(child: child.id, list: item.id))
        var next = old
        XCTAssertEqual(next.prompt, "f")
        try next.answer("f", now: Date())
        try lib.save(next, child: child.id, list: item.id, replacing: old)
        let reopened = WorksheetLibrary(directory: lib.root)
        XCTAssertThrowsError(try reopened.newLearner(japanese: true))
        try reopened.rename(child.id, to: "Aki")
        XCTAssertEqual(try reopened.children().first?.nickname, "Aki")
        XCTAssertEqual(try reopened.open(first, for: child.id), item)
        XCTAssertEqual(try reopened.load(child: child.id, list: item.id)?.prompt, "j")
        XCTAssertEqual(try reopened.children().first?.lists.count, 1)
    }

    func testBuiltInSameTitleAsCustomCannotReplaceOrBeReplacedByIt() throws {
        let lib = try library(), child = try lib.addChild("Ren")
        let custom = try lib.addList("Animals", to: child.id)
        let item = try lib.open(StarterLesson(.enAnimals), for: child.id)
        XCTAssertNotEqual(item.id, custom.id)
        XCTAssertNotEqual(item.title, custom.title)
        let old = try XCTUnwrap(lib.load(child: child.id, list: item.id))
        let other = WorksheetSession(try StarterLesson(.jaSchool).sheet())
        XCTAssertThrowsError(try lib.save(other, child: child.id, list: item.id, replacing: old))
        XCTAssertNil(try lib.load(child: child.id, list: custom.id))
        XCTAssertEqual(try lib.load(child: child.id, list: item.id), old)
    }

    func testWrongRomajiStaysDueAfterReopenAndEnglishPracticeIsSeparate() throws {
        let lib = try library(), child = try lib.newLearner(japanese: true)
        let item = try lib.open(StarterLesson(.jaAnimals), for: child.id)
        let old = try XCTUnwrap(lib.load(child: child.id, list: item.id))
        var next = old
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        for word in ["no", "neko", "tori", "uma", "ushi", "sakana"] {
            try next.answer(word, now: now)
        }
        XCTAssertEqual(next.needsPractice, ["犬"])
        try lib.save(next, child: child.id, list: item.id, replacing: old)
        let english = try lib.open(StarterLesson(.enAnimals), for: child.id)
        XCTAssertEqual(try lib.load(child: child.id, list: english.id)?.prompt, "dog")
        var restored = try XCTUnwrap(lib.load(child: child.id, list: item.id))
        restored.startReview(now: now.addingTimeInterval(86400))
        XCTAssertEqual(restored.prompt, "犬")
        XCTAssertTrue(try restored.answer("inu", now: now.addingTimeInterval(86400)))
        XCTAssertTrue(restored.needsPractice.isEmpty)
    }
}
