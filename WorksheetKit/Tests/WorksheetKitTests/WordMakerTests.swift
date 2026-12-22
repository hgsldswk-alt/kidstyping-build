import Foundation
import XCTest
@testable import WorksheetKit

final class WordMakerTests: XCTestCase {
    private func day(_ number: Int) -> PracticeDay {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return PracticeDay(Date(timeIntervalSince1970: Double(number) * 86400), calendar: c)
    }

    func testAllCombinationsAndFullCardInput() throws {
        let pack = try WordBank.bundled()
        XCTAssertEqual(pack.groups.flatMap(\.items).count, 61)
        var codes = Set<String>()
        for group in pack.groups {
            XCTAssertNil(group.test.code)
            for i in group.outgoing {
                for mask in [false,true] {
                    for scene in WordScene.allCases {
                        let r = WordRiddle(group: group, index: i, hideAll: mask, scene: scene)
                        let code = try XCTUnwrap(r.code)
                        let text = try XCTUnwrap(r.message)
                        XCTAssertTrue(codes.insert(code).inserted)
                        XCTAssertEqual(code.utf8.count, 24)
                        XCTAssertFalse(code.contains(group.id))
                        XCTAssertFalse(text.lowercased().contains(r.word.word))
                        XCTAssertFalse(text.lowercased().contains(r.word.keys))
                        XCTAssertEqual(pack.receive(code),r)
                        XCTAssertEqual(pack.receive(text),r)
                        XCTAssertNil(pack.receive("x" + text))
                        XCTAssertNil(pack.receive(String(code.dropLast())))
                        XCTAssertTrue(r.accepts(r.word.keys))
                    }
                }
            }
        }
        XCTAssertEqual(codes.count,294)
        XCTAssertNil(pack.receive("KM1:en-at.1.0.1.X"))
        XCTAssertNil(pack.receive(String(repeating:"a", count:513)))
        let legacy = PracticeCard(.jaSchool, second: true)
        XCTAssertEqual(PracticeCard(code: legacy.code),legacy)
        XCTAssertNil(pack.receive(legacy.code))
    }

    func testReservedAfterRestartAndNoRepeatLesson() throws {
        let bank = try WordBank.bundled()
        let group = bank.courses(false)[0]
        var book = WordBook(owner: UUID())
        book.demonstrate(group, day: day(1))
        XCTAssertThrowsError(try book.check("rat", on: group.test, day: day(1)))
        XCTAssertTrue(try book.check("bat", on: group.lesson, day: day(1)))
        XCTAssertFalse(book.due(group,day: day(1)))
        XCTAssertNotEqual(book.next(in: bank.courses(false),day: day(1))?.id,group.lesson.id)
        let data = try JSONEncoder().encode(book)
        book = try JSONDecoder().decode(WordBook.self,from: data)
        XCTAssertEqual(book.next(in: bank.courses(false),day: day(2)),group.test)
        XCTAssertTrue(try book.check("rat", on: group.test, day: day(2)))
        XCTAssertTrue(book.records[group.test.id]?.independent == true)
        XCTAssertFalse(book.due(group,day: day(3)))
    }

    func testGuidanceMistakeAndAssistedTransfer() throws {
        let bank = try WordBank.bundled()
        let group = bank.courses(false)[0]
        let q = group.lesson
        XCTAssertEqual(q.guide(""),.key("b"))
        XCTAssertEqual(q.guide("bx"),.erase)
        XCTAssertEqual(q.guide("ba"),.key("t"))
        XCTAssertEqual(q.guide("BAT"),.ready)
        let japan = bank.courses(true)[0].lesson
        XCTAssertEqual(japan.guide("ka"),.key("g"))
        var book = WordBook(owner: UUID())
        XCTAssertFalse(try book.check("cat", on: q, day: day(4)))
        XCTAssertTrue(try book.check("bat", on: q, day: day(4)))
        XCTAssertFalse(try XCTUnwrap(book.records[q.id]).independent)
        try book.askForHelp(group.test, day: day(5))
        XCTAssertTrue(try book.check("rat", on: group.test, day: day(5)))
        XCTAssertFalse(try XCTUnwrap(book.records[group.test.id]).independent)
        XCTAssertEqual(book.next(in:[group],day:day(6))?.id,q.id)
    }

    func testChildIsolationCancelCorruptAndStale() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let library = WorksheetLibrary(directory: dir)
        let one = try library.addChild("One")
        let two = try library.addChild("Two")
        let original = try library.game(for: one.id)
        let bank = try WordBank.bundled()
        let course = bank.courses(true)[0]
        let code = try XCTUnwrap(course.lesson.code)
        XCTAssertEqual(bank.receive(code),bank.receive(code))
        XCTAssertEqual(try library.game(for: one.id),original)
        var edited = original
        edited.demonstrate(course,day:day(9))
        try library.saveGame(edited,replacing:original)
        XCTAssertThrowsError(try library.saveGame(original,replacing:original))
        XCTAssertTrue(try library.game(for: two.id).records.isEmpty)
        XCTAssertEqual(try WorksheetLibrary(directory: dir).game(for:one.id),edited)
        let file = library.gameURL(one.id)
        let corrupt = Data([0x80])
        try corrupt.write(to:file)
        XCTAssertThrowsError(try library.saveGame(edited,replacing:edited))
        XCTAssertEqual(try Data(contentsOf:file),corrupt)
    }

    func testNewerAppendOnlyBankAndRejectedChanges() throws {
        let old = try WordBank.bundled()
        let data = try JSONEncoder().encode(old)
        XCTAssertThrowsError(try WordBank.decode(data,after: old))
        XCTAssertThrowsError(try WordBank.decode(Data(data.dropLast()),after:old))
        let words = ["bed","red","fed","led","wed"].map {
            WordBank.Picture(word:$0,picture:"🟢",clue:"A puzzle",keys:$0)
        }
        let extra = WordBank.Group(id:"en-ed",part:"ed",items:words)
        let update = WordBank(version:old.version+1,groups:old.groups+[extra])
        let decoded = try WordBank.decode(JSONEncoder().encode(update),after:old)
        XCTAssertEqual(decoded,update)
        let bad = WordBank(version:old.version+1,groups:[extra]+old.groups)
        XCTAssertThrowsError(try WordBank.decode(JSONEncoder().encode(bad),after:old))
        XCTAssertEqual(decoded.receive(try XCTUnwrap(old.groups[0].lesson.code)),old.groups[0].lesson)
    }

    func testWorldTermsRegionsAndRetries() throws {
        let world = try World.bundled()
        XCTAssertEqual(world.cards.count,108)
        for stage in 0...8 { XCTAssertEqual(world.cards.filter { $0.level == stage }.count,12) }
        for lang in World.languages {
            XCTAssertEqual(Set(world.cards.map { $0.term(lang,"") }).count,108)
        }
        let c = try XCTUnwrap(world.cards.first { $0.term("en","US") == "color" })
        XCTAssertTrue(c.accepts("colour","en","GB"))
        XCTAssertFalse(c.accepts("colour","en","US"))
        let us = c.scoreKey("en","US",2)
        let gb = c.scoreKey("en","GB",2)
        XCTAssertNotEqual(us,gb)
        XCTAssertNotEqual(us,c.scoreKey("en","US",0))
        let mx = try XCTUnwrap(world.cards.first { $0.term("es","MX") == "computadora" })
        XCTAssertTrue(mx.accepts("ordenador","es","ES"))
        var book = WordBook(owner: UUID())
        book.markWorld(us,correct:false,day:day(1))
        book.markWorld(us,correct:true,day:day(1))
        XCTAssertEqual(book.retries[us],day(1))
        XCTAssertNil(book.records[gb])
        book.markWorld(us,correct:true,day:day(2))
        XCTAssertNil(book.retries[us])
        XCTAssertFalse(try XCTUnwrap(book.records[us]).independent)
    }

    @MainActor func testMakerQRReadbackFromPNG() throws {
        let bank = try WordBank.bundled()
        for g in bank.groups {
            let card = WordRiddle(group:g,index:2,hideAll:true,scene:.beach)
            #if os(iOS)
            let data = try XCTUnwrap(WordMakerView.makePNG(card))
            let token = try PracticeCardImage.payload(data)
            #else
            let bitmap = try XCTUnwrap(PracticeCardImage.render(code: try XCTUnwrap(card.code)))
            let token = try PracticeCardImage.payload(bitmap)
            #endif
            XCTAssertEqual(bank.receive(token),card)
        }
    }
}