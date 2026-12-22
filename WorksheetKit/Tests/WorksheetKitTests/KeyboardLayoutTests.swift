import XCTest
@testable import WorksheetKit

final class KeyboardLayoutTests: XCTestCase {
    func testQwertyColumnRuleMatchesExistingFingerTable() {
        for key in FingerKeyboard.rows.joined() {
            XCTAssertEqual(KeyboardLayout.qwerty.finger(key), FingerKeyboard.finger(key), String(key))
        }
    }

    func testEveryLayoutKeyIsUniqueAndHasAFinger() {
        for layout in KeyboardLayout.allCases {
            let keys = Array(layout.rows.joined())
            XCTAssertEqual(Set(keys).count, keys.count, layout.rawValue)
            for key in keys { XCTAssertNotNil(layout.finger(key), "\(layout) \(key)") }
        }
    }

    func testGermanAndFrenchSwapsLandOnTheRightFingers() {
        XCTAssertEqual(KeyboardLayout.qwertz.finger("z"), .index)
        XCTAssertEqual(KeyboardLayout.qwertz.finger("y"), .little)
        XCTAssertEqual(KeyboardLayout.qwertz.finger("ü"), .little)
        XCTAssertEqual(KeyboardLayout.qwertz.finger("ä"), .little)
        XCTAssertNil(KeyboardLayout.qwertz.finger("ß"))
        XCTAssertEqual(KeyboardLayout.azerty.finger("a"), .little)
        XCTAssertEqual(KeyboardLayout.azerty.finger("q"), .little)
        XCTAssertEqual(KeyboardLayout.azerty.finger("m"), .little)
        XCTAssertEqual(KeyboardLayout.azerty.isLeftHand("w"), true)
        XCTAssertEqual(KeyboardLayout.forLanguage("de"), .qwertz)
        XCTAssertEqual(KeyboardLayout.forLanguage("ja"), .qwerty)
    }

    func testHangulKeystrokes() {
        XCTAssertEqual(Hangul.keystrokes("고양이"), Array("ㄱㅗㅇㅑㅇㅇㅣ"))
        XCTAssertEqual(Hangul.keystrokes("거북이"), Array("ㄱㅓㅂㅜㄱㅇㅣ"))
        XCTAssertEqual(Hangul.keystrokes("닭"), Array("ㄷㅏㄹㄱ"))
        XCTAssertEqual(Hangul.keystrokes("과자"), Array("ㄱㅗㅏㅈㅏ"))
        XCTAssertEqual(Hangul.keystrokes("열대 저기압"), Array("ㅇㅕㄹㄷㅐ ㅈㅓㄱㅣㅇㅏㅂ"))
        XCTAssertEqual(Hangul.keystrokes("빵"), Array("ㅃㅏㅇ"))
        XCTAssertTrue(KeyboardLayout.dubeolsik.needsShift("ㅃ"))
        XCTAssertEqual(KeyboardLayout.dubeolsik.finger("ㅃ"), .little)
    }

    func testEveryKoreanWordInTheContentPackIsTypable() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "World", withExtension: "json"))
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8), text.contains("\"ko\"") else { return }
        let book = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let cards = book?["cards"] as? [[String: Any]] ?? []
        for card in cards {
            guard let word = (card["terms"] as? [String: String])?["ko"] else { continue }
            for key in Hangul.keystrokes(word) where key != " " {
                XCTAssertNotNil(KeyboardLayout.dubeolsik.finger(key), "\(word) \(key)")
            }
        }
    }
}
