import Foundation
import XCTest
import CryptoKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import WorksheetKit

final class PracticeCardTests: XCTestCase {
    private func library() throws -> WorksheetLibrary {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return WorksheetLibrary(directory: url)
    }

    func testAllAllowedCardsRoundTripAndAlternateHasNoSharedQuestions() throws {
        XCTAssertEqual(PracticeCard.available.count, 14)
        XCTAssertEqual(Set(PracticeCard.available.map(\.code)).count, 14)
        for card in PracticeCard.available {
            XCTAssertEqual(PracticeCard(code: card.code), card)
            XCTAssertEqual(PracticeCard(code: "\n " + card.code + "\r\n"), card)
            XCTAssertEqual(card.swapped.swapped, card)
            let first = try card.lesson.sheet(), other = try card.swapped.lesson.sheet()
            XCTAssertEqual(first.items.count, 3)
            XCTAssertEqual(other.items.count, 3)
            XCTAssertTrue(Set(first.items.map(\.cue)).isDisjoint(with: other.items.map(\.cue)))
            XCTAssertNil(PracticeCard(lesson: StarterLesson(card.course)))
        }
    }

    func testNativeQRPNGReadbackForAllFourteenCardsAndBadImage() throws {
        for card in PracticeCard.available {
            let image = try XCTUnwrap(PracticeCardImage.render(card))
            let png = NSMutableData()
            let destination = try XCTUnwrap(CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            XCTAssertTrue(CGImageDestinationFinalize(destination))
            XCTAssertEqual(try PracticeCardImage.read(png as Data), card)
        }
        XCTAssertThrowsError(try PracticeCardImage.read(Data()))
        XCTAssertThrowsError(try PracticeCardImage.read(Data("TK1:not-an-image".utf8)))
        XCTAssertThrowsError(try PracticeCardImage.read(Data(repeating: 0, count: 20 * 1024 * 1024 + 1)))
    }

    func testAllPrintablePNGsAndCompleteTextAreReadableAndReturnOriginalSet() throws {
        for card in PracticeCard.available {
            let png = try XCTUnwrap(PracticeCardImage.picturePNG(card))
            let source = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            XCTAssertEqual(image.width, 1280)
            XCTAssertEqual(image.height, 1600)
            XCTAssertEqual(try PracticeCardImage.read(png), card)
            for width in [896, 640, 480] {
                let maxSide = width * 5 / 4
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxSide
                ]
                let smaller = try XCTUnwrap(CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary))
                XCTAssertEqual(smaller.width, width)
                XCTAssertEqual(try PracticeCardImage.read(smaller), card, "\(card.lesson.key) at \(width)")
            }
            XCTAssertEqual(PracticeCard(code: card.publicText), card)
            XCTAssertEqual(PracticeCard(code: card.publicText.replacingOccurrences(of: "\n", with: "\r\n")), card)
            XCTAssertNil(PracticeCard(code: card.publicText + "\nAki 3/3"))
            XCTAssertNil(PracticeCard(code: card.publicText.replacingOccurrences(of: card.code, with: card.swapped.code)))
            XCTAssertTrue(card.publicText.utf8.count <= 512)
        }
    }

    func testReadingAndRiddleCodeAndTextDoNotRevealAnswers() throws {
        for card in PracticeCard.available where card.course.kind != .typing {
            var encoded = String(card.code.dropFirst(4))
                .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while encoded.count % 4 != 0 { encoded.append("=") }
            let payload = try XCTUnwrap(Data(base64Encoded: encoded))
            let publicFields = ["three", card.lesson.key, card.course.kind.rawValue] + card.prompts
            let fingerprint = SHA256.hash(data: Data(publicFields.joined(separator: "\n").utf8))
            XCTAssertEqual(payload, Data(fingerprint.prefix(12)))
            XCTAssertEqual(card.code.utf8.count, 20)
            let lines = card.publicText.components(separatedBy: "\n")
            XCTAssertEqual(card.prompts.count, 3)
            XCTAssertFalse(card.publicText.contains("\t"))
            for (i, row) in card.lesson.rows.enumerated() {
                let columns = row.components(separatedBy: "\t")
                XCTAssertEqual(columns.count, 2)
                XCTAssertEqual(columns[0], card.prompts[i])
                let answer = columns[1].lowercased()
                let fields = [card.lesson.title, card.lesson.course.title, card.instruction,
                              PracticeCard.appName] + card.prompts + Array(lines.dropLast())
                for field in fields {
                    XCTAssertFalse(field.lowercased().contains(answer), "\(card.lesson.key) leaks \(answer) in \(field)")
                }
                XCTAssertFalse(card.prompts.contains(columns[1]))
            }
        }
    }

    func testPreviousFullTextAndTK1RetainIdentityWithoutReprintingOldTitle() throws {
        let previous = "がっこう · B\nよみかたを ローマ字で かいてみよう。\n1. 学校\n2. 教室\n3. 友達\nTK1:2jF0vBKR3xZbnbht"
        let card = try XCTUnwrap(PracticeCard(code: previous))
        XCTAssertEqual(card, PracticeCard(.jaSchool, second: true))
        XCTAssertEqual(card.code, "TK1:2jF0vBKR3xZbnbht")
        XCTAssertEqual(PracticeCard(code: card.code), card)
        XCTAssertEqual(PracticeCard(code: previous.replacingOccurrences(of: "\n", with: "\r\n")), card)
        XCTAssertEqual(card.lesson.title, "まなび · B")
        XCTAssertFalse(card.publicText.contains("がっこう"))
        XCTAssertNil(PracticeCard(code: previous + "\n3/3"))
        XCTAssertNil(PracticeCard(code: previous.replacingOccurrences(of: "友達", with: "大人")))
        for item in PracticeCard.available {
            let oldTitle = item.course == .jaSchool ? "がっこう" + (item.second ? " · B" : " · A") : item.lesson.title
            let lines = item.publicText.components(separatedBy: "\n")
            XCTAssertEqual(lines.first, "KidsTyping")
            let prior = ([oldTitle] + Array(lines.dropFirst(2))).joined(separator: "\n")
            XCTAssertEqual(PracticeCard(code: prior), item)
            XCTAssertNil(PracticeCard(code: prior.replacingOccurrences(of: item.code, with: item.swapped.code)))
        }
    }

    func testOpeningLegacySchoolTitleKeepsOriginalCatalogMistakeAndProgress() throws {
        let lib = try library(), owner = try lib.addChild("Sample")
        let lesson = StarterLesson(.jaSchool, part: .b)
        let entry = try lib.open(lesson, for: owner.id)
        let old = try XCTUnwrap(lib.load(child: owner.id, list: entry.id))
        var attempted = old
        try attempted.answer("no", now: Date())
        try lib.save(attempted, child: owner.id, list: entry.id, replacing: old)
        let path = lib.root.appendingPathComponent("library.json")
        let oldEntry = WorksheetLibrary.ListEntry(id: entry.id, title: "がっこう · B", lessonKey: lesson.key)
        let fixture: [String: Any] = ["version": 1, "children": [[
            "id": owner.id.uuidString, "nickname": owner.nickname, "symbol": owner.symbol,
            "lists": [["id": entry.id.uuidString, "title": oldEntry.title, "lessonKey": lesson.key]]
        ]]]
        let bytes = try JSONSerialization.data(withJSONObject: fixture)
        try bytes.write(to: path, options: .atomic)
        let file = lib.documentURL(child: owner.id, list: entry.id)
        let before = try Data(contentsOf: file)
        let again = WorksheetLibrary(directory: lib.root)
        let card = try XCTUnwrap(PracticeCard(code: "TK1:2jF0vBKR3xZbnbht"))
        let existing = try again.open(card.lesson, for: owner.id)
        let child = try XCTUnwrap(again.children().first)
        XCTAssertEqual(existing, oldEntry)
        XCTAssertEqual(child.displayTitle(for: existing), "まなび · B")
        XCTAssertEqual(try Data(contentsOf: path), bytes)
        XCTAssertEqual(try Data(contentsOf: file), before)
        let next = try XCTUnwrap(again.load(child: owner.id, list: existing.id))
        XCTAssertEqual(next.prompt, "教室")
        XCTAssertEqual(next.needsPractice, ["学校"])
        let custom = try again.addList("まなび · B", to: child.id)
        let refreshed = try XCTUnwrap(again.children().first)
        XCTAssertEqual(refreshed.displayTitle(for: custom), custom.title)
        XCTAssertEqual(refreshed.displayTitle(for: existing), "まなび · B (2)")
        XCTAssertEqual(try Data(contentsOf: file), before)
    }

    func testPayloadIsFixedAndCannotCarryPersonalFields() throws {
        let card = PracticeCard(.enAnimals)
        XCTAssertEqual(card.code, "TK1:FfJWfgP1L6VDpalF")
        let invalid = ["", "TK1:", String(card.code.dropLast()), card.code + "A", card.code + "=",
                       "TK2:" + String(card.code.dropFirst(4)), card.code + "\nscore=9",
                       String(repeating: "A", count: 513), "TK1:" + Data("private worksheet".utf8).base64EncodedString()]
        for input in invalid { XCTAssertNil(PracticeCard(code: input)) }
    }

    func testCancelByDiscardingPreviewLeavesCatalogAndExistingListAlone() throws {
        let lib = try library(), child = try lib.addChild("Sample")
        let own = try lib.addList("Animals · A", to: child.id)
        let catalog = lib.root.appendingPathComponent("library.json")
        let file = lib.documentURL(child: child.id, list: own.id)
        let before = try Data(contentsOf: catalog), words = try Data(contentsOf: file)
        let code = PracticeCard(.enAnimals).code
        XCTAssertEqual(PracticeCard(code: code)?.lesson.rows, ["dog", "cat", "bird"])
        XCTAssertNil(PracticeCard(code: String(code.dropFirst())))
        XCTAssertEqual(try Data(contentsOf: catalog), before)
        XCTAssertEqual(try Data(contentsOf: file), words)
        XCTAssertEqual(try lib.children().first?.lists, [own])
    }

    func testReceiveDuplicateKeepsAnswerHintAndSameTitleCustomList() throws {
        let lib = try library(), a = try lib.addChild("Aki"), b = try lib.addChild("Ren")
        let own = try lib.addList("Animals · A", to: a.id)
        let card = try XCTUnwrap(PracticeCard(code: PracticeCard(.enAnimals).code))
        let first = try lib.open(card.lesson, for: a.id)
        XCTAssertNotEqual(first.title, own.title)
        let old = try XCTUnwrap(lib.load(child: a.id, list: first.id))
        var next = old
        try next.answer("wrong", now: Date())
        _ = try next.requestHint()
        try lib.save(next, child: a.id, list: first.id, replacing: old)
        let file = lib.documentURL(child: a.id, list: first.id)
        let bytes = try Data(contentsOf: file)
        let again = WorksheetLibrary(directory: lib.root)
        XCTAssertEqual(try again.open(card.lesson, for: a.id), first)
        XCTAssertEqual(try Data(contentsOf: file), bytes)
        let restored = try XCTUnwrap(again.load(child: a.id, list: first.id))
        XCTAssertEqual(restored.prompt, "cat")
        XCTAssertTrue(restored.hintShown)
        XCTAssertEqual(restored.needsPractice, ["dog"])
        let reply = try again.open(card.swapped.lesson, for: a.id)
        XCTAssertEqual(try again.load(child: a.id, list: reply.id)?.prompt, "horse")
        let peer = try again.open(card.lesson, for: b.id)
        XCTAssertEqual(try again.load(child: b.id, list: peer.id)?.prompt, "dog")
        XCTAssertNil(try again.load(child: a.id, list: own.id))
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func testCorruptCardProgressCannotBeRecreatedByReimport() throws {
        let lib = try library(), a = try lib.addChild("Aki")
        let lesson = PracticeCard(.jaNature).lesson
        let item = try lib.open(lesson, for: a.id)
        let file = lib.documentURL(child: a.id, list: item.id)
        let damaged = Data("{".utf8)
        try damaged.write(to: file, options: .atomic)
        XCTAssertThrowsError(try lib.open(lesson, for: a.id))
        XCTAssertEqual(try Data(contentsOf: file), damaged)
        XCTAssertEqual(try lib.children().first?.lists, [item])
    }
}
