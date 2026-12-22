import XCTest
@testable import WorksheetKit

final class FingerKeyboardTests: XCTestCase {
    func testThirtyKeysWithFAndJOnIndexFingers() {
        let keys = FingerKeyboard.rows.joined()
        XCTAssertEqual(keys.count, 30)
        XCTAssertEqual(Set(keys).count, 30)
        for (expected, group) in [(FingerKeyboard.Finger.little, "qazp;-"), (.ring, "wsxol."), (.middle, "edcik,"), (.index, "rtfgvbyuhjnm")] {
            for key in group { XCTAssertEqual(FingerKeyboard.finger(key), expected) }
        }
        XCTAssertNil(FingerKeyboard.finger(" "))
    }

    func testMixedInputAndDeletionKeepFullCharacters() {
        var text = "Aか\u{3099}"
        FingerKeyboard.apply(.backspace, to: &text)
        XCTAssertEqual(text, "A")
        for key in " n'a-" { FingerKeyboard.apply(.key(key), to: &text) }
        XCTAssertEqual(text, "A n'a-")
        for _ in 0..<9 { FingerKeyboard.apply(.backspace, to: &text) }
        XCTAssertTrue(text.isEmpty)
        for _ in 0..<721 { FingerKeyboard.apply(.key("a"), to: &text) }
        XCTAssertEqual(text.count, 720)
    }

    func testCorrectedTypoIsOneAnswerWithoutHint() throws {
        var deck = WorksheetSession(try WorksheetDraft(paste: "学校（がっこう）", kind: .reading).confirmed())
        var text = ""
        for key in "gakx" { FingerKeyboard.apply(.key(key), to: &text) }
        FingerKeyboard.apply(.backspace, to: &text)
        for key in "kou" { FingerKeyboard.apply(.key(key), to: &text) }
        XCTAssertTrue(try deck.answer(text, now: Date()))
        XCTAssertEqual(deck.results.count, 1)
        XCTAssertEqual(deck.roundIndependentCorrect, 1)
        XCTAssertTrue(deck.needsPractice.isEmpty)
    }

    func testGuidanceOnlyAfterHintAndFollowsGeminationAndAlternateSpellings() throws {
        var deck = WorksheetSession(try WorksheetDraft(paste: "学校（がっこう）\n山（やま）", kind: .reading).confirmed())
        XCTAssertNil(deck.guidance(for: "ga"))
        _ = try deck.requestHint()
        let word = "gakkou"
        for i in word.indices {
            XCTAssertEqual(deck.guidance(for: String(word[..<i])), .key(word[i]))
        }
        XCTAssertEqual(deck.guidance(for: "gakx"), .erase)
        XCTAssertEqual(deck.guidance(for: "gak"), .key("k"))
        XCTAssertEqual(deck.guidance(for: "gaxt"), .key("u"))
        XCTAssertEqual(deck.guidance(for: "gaxtukou"), .ready)
        XCTAssertEqual(deck.guidance(for: "がっこう"), .ready)
        XCTAssertEqual(deck.guidance(for: "ガッ"), .system("こ"))
        XCTAssertEqual(deck.guidance(for: "GAKKOU"), .ready)
        XCTAssertTrue(try deck.answer(word, now: Date(), elapsedSeconds: 4))
        XCTAssertNil(deck.guidance(for: ""))
        XCTAssertTrue(deck.results[0].usedHint)
        XCTAssertNil(deck.results[0].speedSample)
        XCTAssertEqual(deck.independentCorrect, 0)
    }

    func testEveryReadingHintCanFinishAndAllExistingAlternativesStillGrade() throws {
        let cases = ["し":["si","shi"], "ち":["chi","ti"], "きゃ":["kya","kixya"],
                     "しんよう":["shinnyou","shin'you"], "まっちゃ":["matcha","maccha","mattya"],
                     "にほん":["nihonn","nihon'"], "コーヒー":["ko-hi-"]]
        for (reading, spellings) in cases {
            var deck = WorksheetSession(try WorksheetDraft(paste: reading, kind: .reading).confirmed())
            _ = try deck.requestHint()
            for word in spellings {
                for i in word.indices {
                    let prefix = String(word[..<i])
                    guard case .key(let key) = deck.guidance(for: prefix) else {
                        return XCTFail("No continuation for \(prefix) in \(word)")
                    }
                    XCTAssertNotEqual(deck.readingProgress(prefix + String(key)), .incorrect)
                }
                XCTAssertEqual(deck.guidance(for: word), .ready)
            }
        }
    }

    func testHintOnDiskResumesButDoesNotMoveToAnotherWordOrStoreInput() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("test.json")
        var deck = WorksheetSession(try WorksheetDraft(paste: "blue sky\nhello", kind: .typing).confirmed())
        _ = try deck.requestHint()
        XCTAssertEqual(deck.guidance(for: "blue"), .key(" "))
        XCTAssertEqual(deck.guidance(for: "blue "), .key("s"))
        XCTAssertEqual(deck.guidance(for: "ＢＬＵＥ  Ｓ"), .key("k"))
        XCTAssertEqual(deck.guidance(for: "wrong-typed-123"), .erase)
        try deck.save(to: file)
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("wrong-typed-123"))
        var restored = try WorksheetSession.load(from: file)
        XCTAssertEqual(restored.guidance(for: ""), .key("b"))
        XCTAssertTrue(try restored.answer("blue sky", now: Date()))
        XCTAssertNil(restored.guidance(for: ""))
        XCTAssertTrue(try restored.answer("hello", now: Date()))
        XCTAssertEqual(restored.independentCorrect, 1)
    }

    func testGuidanceNamesHandsAndSupportsSpecialKeys() throws {
        XCTAssertEqual(FingerKeyboard.instruction(.key("f"), japanese: false), "Left index finger · F")
        XCTAssertEqual(FingerKeyboard.instruction(.key("j"), japanese: true), "右の人さしゆび · J")
        var deck = WorksheetSession(try WorksheetDraft(paste: "it's\ncafé", kind: .typing).confirmed())
        _ = try deck.requestHint()
        XCTAssertEqual(deck.guidance(for: "it"), .key("'"))
        XCTAssertTrue(try deck.answer("it's", now: Date()))
        _ = try deck.requestHint()
        XCTAssertEqual(deck.guidance(for: "caf"), .system("é"))
    }
}
