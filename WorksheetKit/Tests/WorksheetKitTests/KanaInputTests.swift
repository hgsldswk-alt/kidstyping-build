import Foundation
import XCTest
@testable import WorksheetKit

final class KanaInputTests: XCTestCase {
    func testBasicKanaAndAlternatives() {
        for (kana, spellings) in [("し","shi si"), ("ち","chi ti"), ("つ","tsu tu"), ("ふ","fu hu"),
                                  ("じ","ji zi"), ("きゃ","kya kixya kilya"), ("しょ","sho syo shixyo"),
                                  ("きって","kitte kixtute kiltute"), ("まっちゃ","matcha maccha mattya"),
                                  ("がっこう","gakkou gaxtukou"), ("コーヒー","ko-hi-"),
                                  ("とうきょう","toukyou"), ("しんよう","shinnyou shin'you"),
                                  ("あんな","anna annna an'na"), ("にほん","nihonn nihon'"), ("きんか","kinka kinnka kin'ka")] {
            for s in spellings.split(separator: " ") {
                XCTAssertEqual(KanaInput.check(String(s), reading: kana), .complete, String(s))
            }
        }
    }

    func testIncompleteAndIncorrectDoNotGradeAsComplete() {
        XCTAssertEqual(KanaInput.check("sh", reading: "し"), .incomplete)
        XCTAssertEqual(KanaInput.check("kit", reading: "きって"), .incomplete)
        XCTAssertEqual(KanaInput.check("gakou", reading: "がっこう"), .incorrect)
        XCTAssertEqual(KanaInput.check("shinyou", reading: "しんよう"), .incorrect)
        XCTAssertEqual(KanaInput.check("ka", reading: "かあ"), .incomplete)
        XCTAssertEqual(KanaInput.check("SI", reading: "シ"), .complete)
        XCTAssertEqual(KanaInput.check("n", reading: "ん"), .incomplete)
        XCTAssertEqual(KanaInput.check("nna", reading: "んあ"), .complete)
        XCTAssertEqual(KanaInput.check("na", reading: "んあ"), .incorrect)
    }

    func testScalesWithWordLengthAndReviewAcceptsAlternateSpelling() throws {
        let readings = String(repeating: "し", count: 100)
        XCTAssertEqual(KanaInput.check(String(repeating: "shi", count: 100), reading: readings), .complete)
        let draft = try WorksheetDraft(paste: "学校（がっこう）\n切手（きって）", kind: .reading)
        var session = WorksheetSession(try draft.confirmed())
        XCTAssertEqual(session.readingProgress("gakk"), .incomplete)
        XCTAssertTrue(try session.answer("gakkou", now: Date()))
        XCTAssertTrue(try session.answer("kiltute", now: Date()))
        XCTAssertEqual(session.independentCorrect, 2)
    }
}
