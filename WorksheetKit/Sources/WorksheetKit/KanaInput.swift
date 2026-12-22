import Foundation

public enum KanaInput {
    public enum State: Equatable { case incomplete, complete, incorrect }

    private static let spellings: [String: [String]] = {
        var table: [String: [String]] = [:]
        let rows: [(String, String)] = [
            ("あいうえお","a i u e o"), ("かきくけこ","ka ki ku ke ko"),
            ("さしすせそ","sa shi/si su se so"), ("たちつてと","ta chi/ti tsu/tu te to"),
            ("なにぬねの","na ni nu ne no"), ("はひふへほ","ha hi fu/hu he ho"),
            ("まみむめも","ma mi mu me mo"), ("やゆよ","ya yu yo"),
            ("らりるれろ","ra ri ru re ro"), ("わを","wa wo"),
            ("がぎぐげご","ga gi gu ge go"), ("ざじずぜぞ","za ji/zi zu ze zo"),
            ("だぢづでど","da di du de do"), ("ばびぶべぼ","ba bi bu be bo"),
            ("ぱぴぷぺぽ","pa pi pu pe po"), ("ぁぃぅぇぉ","xa/la xi/li xu/lu xe/le xo/lo"),
            ("ゃゅょゎ","xya/lya xyu/lyu xyo/lyo xwa/lwa"), ("っゔー","xtu/ltu/xtsu/ltsu vu -"),
            ("ゐゑゕゖ","wyi wye xka/lka xke/lke")
        ]
        for (kana, spellings) in rows {
            let tokens = spellings.split(separator: " ")
            precondition(tokens.count == kana.count)
            for (c, token) in zip(kana, tokens) {
                table[String(c)] = token.split(separator: "/").map(String.init)
            }
        }
        let stems = ["き":["ky"], "ぎ":["gy"], "し":["sh","sy"], "じ":["j","jy","zy"],
                     "ち":["ch","ty","cy"], "ぢ":["dy"], "に":["ny"], "ひ":["hy"],
                     "び":["by"], "ぴ":["py"], "み":["my"], "り":["ry"]]
        for (prefix, forms) in stems {
            for (suffix, vowel) in [("ゃ","a"),("ゅ","u"),("ょ","o"),("ぇ","e")] {
                table[prefix+suffix] = forms.map { $0+vowel }
            }
        }
        for (prefix, stem) in [("ふ","f"),("ゔ","v"),("つ","ts")] {
            for (suffix, vowel) in [("ぁ","a"),("ぃ","i"),("ぇ","e"),("ぉ","o")] {
                table[prefix+suffix] = [stem+vowel]
            }
        }
        table["てぃ"] = ["thi"]; table["でぃ"] = ["dhi"]
        table["うぃ"] = ["wi"]; table["うぇ"] = ["we"]; table["うぉ"] = ["who"]
        table[" "] = [" "]
        return table
    }()

    public static func supports(_ reading: String) -> Bool {
        let kana = reading.kana
        return !kana.isEmpty && kana.allSatisfy { $0 == "ん" || spellings[String($0)] != nil }
    }

    private static func tokens(_ kana: [Character], at i: Int) -> [(String, Int)] {
        let c = kana[i]
        let next: Character? = i+1 < kana.count ? kana[i+1] : nil
        if c == "ん" {
            var forms = ["nn", "n'"]
            if let next, !"あいうえおやゆよん".contains(next) { forms.insert("n", at: 0) }
            return forms.map { ($0,1) }
        }
        var choices: [(String, Int)] = []
        if let next, let pair = spellings[String([c,next])] {
            choices += pair.map { ($0,2) }
        }
        choices += (spellings[String(c)] ?? []).map { ($0,1) }
        return choices
    }

    public static func firstHint(for reading: String) -> String? {
        let kana = Array(reading.kana)
        guard !kana.isEmpty else { return nil }
        return tokens(kana, at: 0).first.map { String($0.0.prefix(1)) }
    }

    public static func check(_ input: String, reading: String) -> State {
        match(input, reading: reading).state
    }

    static func match(_ input: String, reading: String) -> (state: State, next: Character?) {
        let kana = Array(reading.kana)
        let letters = Array(input.precomposedStringWithCompatibilityMapping.lowercased())
        guard !kana.isEmpty, kana.count <= 120, letters.count <= 720 else { return (.incorrect, nil) }
        var states = Array(repeating: Set<Int>(), count: kana.count+1)
        states[0].insert(0)
        var nextKey: Character?
        for i in kana.indices where !states[i].isEmpty {
            var choices = tokens(kana, at: i)
            if kana[i] == "っ", i+1 < kana.count, kana[i+1] != "っ" {
                var doubled: [(String, Int)] = []
                for (following, count) in tokens(kana, at: i+1) {
                    guard let lead = following.first, !"aiueonxy -".contains(lead) else { continue }
                    doubled.append((String(lead)+following,count+1))
                    if following.hasPrefix("ch") { doubled.append(("t"+following,count+1)) }
                }
                choices = doubled + choices
            }
            for offset in states[i].sorted() {
                let remaining = letters[offset...]
                for (choice, width) in choices {
                    if remaining.starts(with: choice) {
                        states[i+width].insert(offset+choice.count)
                    } else if nextKey == nil, choice.starts(with: remaining) {
                        nextKey = choice.dropFirst(remaining.count).first
                    }
                }
            }
        }
        if states[kana.count].contains(letters.count) { return (.complete, nil) }
        if let nextKey { return (.incomplete, nextKey) }
        return (.incorrect, nil)
    }
}
