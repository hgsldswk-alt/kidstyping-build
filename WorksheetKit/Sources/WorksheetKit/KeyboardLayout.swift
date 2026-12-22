import Foundation

enum KeyboardLayout: String, CaseIterable, Codable {
    case qwerty, qwertz, azerty, dubeolsik

    var rows: [String] {
        switch self {
        case .qwerty: return FingerKeyboard.rows
        case .qwertz: return ["qwertzuiopü", "asdfghjklöä", "yxcvbnm,.-"]
        case .azerty: return ["azertyuiop", "qsdfghjklm", "wxcvbn,;:!"]
        case .dubeolsik: return ["ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ", "ㅁㄴㅇㄹㅎㅗㅓㅏㅣ", "ㅋㅌㅊㅍㅠㅜㅡ"]
        }
    }

    static func forLanguage(_ code: String) -> KeyboardLayout {
        switch code {
        case "de": return .qwertz
        case "fr": return .azerty
        case "ko": return .dubeolsik
        default: return .qwerty
        }
    }

    private static let shifted: [Character: Character] = ["ㄲ": "ㄱ", "ㄸ": "ㄷ", "ㅃ": "ㅂ", "ㅆ": "ㅅ", "ㅉ": "ㅈ", "ㅒ": "ㅐ", "ㅖ": "ㅔ"]

    func position(of key: Character) -> (row: Int, column: Int)? {
        let base = self == .dubeolsik ? (Self.shifted[key] ?? key) : Character(key.lowercased())
        for (r, row) in rows.enumerated() {
            if let c = Array(row).firstIndex(of: base) { return (r, c) }
        }
        return nil
    }

    func shifted(_ base: Character) -> Character? {
        self == .dubeolsik ? Self.shifted.first { $0.value == base }?.key : nil
    }

    func needsShift(_ key: Character) -> Bool {
        self == .dubeolsik ? Self.shifted[key] != nil : key.isUppercase
    }

    func finger(_ key: Character) -> FingerKeyboard.Finger? {
        guard let p = position(of: key) else { return nil }
        switch p.column {
        case 0: return .little
        case 1: return .ring
        case 2: return .middle
        case 3...6: return .index
        case 7: return .middle
        case 8: return .ring
        default: return .little
        }
    }

    func isLeftHand(_ key: Character) -> Bool? {
        position(of: key).map { $0.column <= 4 }
    }
}

enum Hangul {
    private static let leads = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
    private static let vowels = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
    private static let tails: [String] = ["", "ㄱ", "ㄲ", "ㄳ", "ㄴ", "ㄵ", "ㄶ", "ㄷ", "ㄹ", "ㄺ", "ㄻ", "ㄼ", "ㄽ", "ㄾ", "ㄿ", "ㅀ",
                                          "ㅁ", "ㅂ", "ㅄ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]
    private static let split: [Character: String] = [
        "ㅘ": "ㅗㅏ", "ㅙ": "ㅗㅐ", "ㅚ": "ㅗㅣ", "ㅝ": "ㅜㅓ", "ㅞ": "ㅜㅔ", "ㅟ": "ㅜㅣ", "ㅢ": "ㅡㅣ",
        "ㄳ": "ㄱㅅ", "ㄵ": "ㄴㅈ", "ㄶ": "ㄴㅎ", "ㄺ": "ㄹㄱ", "ㄻ": "ㄹㅁ", "ㄼ": "ㄹㅂ", "ㄽ": "ㄹㅅ",
        "ㄾ": "ㄹㅌ", "ㄿ": "ㄹㅍ", "ㅀ": "ㄹㅎ", "ㅄ": "ㅂㅅ",
    ]

    static func keystrokes(_ text: String) -> [Character] {
        var out: [Character] = []
        for scalar in text.unicodeScalars {
            let v = Int(scalar.value)
            guard (0xAC00...0xD7A3).contains(v) else {
                let c = Character(scalar)
                out += Array(split[c] ?? String(c))
                continue
            }
            let index = v - 0xAC00
            let lead = leads[index / (21 * 28)], vowel = vowels[(index % (21 * 28)) / 28], tail = tails[index % 28]
            out.append(lead)
            out += Array(split[vowel] ?? String(vowel))
            for t in tail { out += Array(split[t] ?? String(t)) }
        }
        return out
    }
}
