import Foundation
import CryptoKit
#if os(iOS) && canImport(BackgroundAssets) && compiler(>=6.2)
import BackgroundAssets
#endif

struct WordBank: Codable, Equatable {
    struct Picture: Codable, Equatable {
        let word: String
        let picture: String
        let clue: String
        let keys: String
    }
    struct Group: Codable, Equatable, Identifiable {
        let id: String
        let part: String
        let items: [Picture]
        var japanese: Bool { id.hasPrefix("ja-") }
        var lesson: WordRiddle { WordRiddle(group: self, index: 2) }
        var test: WordRiddle { WordRiddle(group: self, index: items.count - 1, hideAll: true) }
        var examples: [WordRiddle] { [WordRiddle(group: self, index: 0), WordRiddle(group: self, index: 1)] }
        var outgoing: [Int] { Array(0..<(items.count - 1)) }
    }

    let version: Int
    let groups: [Group]
    func courses(_ japanese: Bool) -> [Group] { groups.filter { $0.japanese == japanese } }
    static func decode(_ data: Data, after prior: Self? = nil) throws -> Self {
        guard data.count <= 2_000_000 else { throw WorksheetProblem.invalidSave }
        let value = try JSONDecoder().decode(Self.self, from: data)
        guard value.version > 0, (2...400).contains(value.groups.count),
              !value.courses(false).isEmpty, !value.courses(true).isEmpty else { throw WorksheetProblem.invalidSave }
        if let prior {
            guard value.version > prior.version, value.groups.count > prior.groups.count,
                  value.groups.starts(with: prior.groups) else { throw WorksheetProblem.invalidSave }
        }
        var ids = Set<String>(), keys = Set<String>(), words = Set<String>()
        for group in value.groups {
            guard group.id.range(of: #"^(en|ja)-[a-z]{1,12}$"#, options: .regularExpression) != nil,
                  ids.insert(group.id).inserted, (5...12).contains(group.items.count),
                  (1...5).contains(group.part.count) else { throw WorksheetProblem.invalidSave }
            for (index, item) in group.items.enumerated() {
                let alphabet = item.keys.allSatisfy { $0.isASCII && $0.isLetter && $0.isLowercase }
                guard alphabet, (2...12).contains(item.keys.count), item.picture.count <= 8,
                      item.picture.contains(where: { $0.unicodeScalars.contains(where: { $0.properties.isEmoji }) }),
                      !item.picture.contains(where: { $0.isLetter || $0.isNumber }),
                      (2...52).contains(item.clue.count), item.clue.cleaned == item.clue,
                      !item.clue.contains("://"), !item.clue.contains("@"),
                      !item.picture.contains(where: { $0.isNewline }),
                      keys.insert((group.japanese ? "ja-" : "en-") + item.keys).inserted,
                      words.insert(item.word).inserted else { throw WorksheetProblem.invalidSave }
                if group.japanese {
                    guard group.part.count == 1, item.word.count == 2, item.word.hasPrefix(group.part),
                          KanaInput.check(item.keys, reading: item.word) == .complete else { throw WorksheetProblem.invalidSave }
                } else {
                    guard group.id == "en-" + group.part, item.word == item.keys,
                          item.word.hasSuffix(group.part), item.word.count > group.part.count else { throw WorksheetProblem.invalidSave }
                }
                let riddle = WordRiddle(group: group, index: index)
                let visible = riddle.publicLines.joined(separator: "\n").lowercased()
                guard !visible.contains(item.word), !visible.contains(item.keys) else { throw WorksheetProblem.invalidSave }
            }
        }
        return value
    }

    static func bundled() throws -> Self {
        guard let url = Bundle.module.url(forResource: "WordBank", withExtension: "json") else {
            throw WorksheetProblem.invalidSave
        }
        return try decode(Data(contentsOf: url))
    }

    static func current() throws -> Self {
        var active = try bundled()
        #if os(iOS) && canImport(BackgroundAssets) && compiler(>=6.2)
        if #available(iOS 26.0, *),
           Bundle.main.object(forInfoDictionaryKey: "BAHasManagedAssetPacks") as? Bool == true {
            let dir = URL.applicationSupportDirectory.appendingPathComponent("ApprovedTypingContent", isDirectory: true)
            let cache = dir.appendingPathComponent("WordBank.json")
            if let data = try? Data(contentsOf: cache), let saved = try? decode(data, after: active) {
                active = saved
            }
            if let data = try? AssetPackManager.shared.contents(at: "Lessons/WordBank.json"),
               let update = try? decode(data, after: active) {
                do {
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    try data.write(to: cache, options: [.atomic, .completeFileProtection])
                    active = update
                } catch { return active }
            }
        }
        #endif
        return active
    }

    func receive(_ input: String) -> WordRiddle? {
        guard input.utf8.count <= 512 else { return nil }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\r\n", with: "\n")
        guard let code = text.components(separatedBy: "\n").last, code.hasPrefix("KM1:") else { return nil }
        guard code.utf8.count == 24, code.dropFirst(4).allSatisfy({ $0.isHexDigit }) else { return nil }
        var matched: WordRiddle?
        for group in groups {
            for i in group.outgoing {
                for scene in WordScene.allCases {
                    for mask in [false, true] {
                        let item = WordRiddle(group: group, index: i, hideAll: mask, scene: scene)
                        if item.code == code {
                            guard matched == nil else { return nil }
                            matched = item
                        }
                    }
                }
            }
        }
        guard let item = matched, let full = item.message,
              code.utf8.elementsEqual(text.utf8) || full.utf8.elementsEqual(text.utf8) else { return nil }
        return item
    }
}

enum WordScene: Int, CaseIterable, Hashable {
    case meadow, moon, beach
    var icon: String { ["🌳","🌙","🏖️"][rawValue] }
}

struct WordRiddle: Equatable {
    let group: WordBank.Group
    let index: Int
    var hideAll = false
    var scene = WordScene.meadow
    var id: String { "\(group.id).\(index)" }
    var word: WordBank.Picture { group.items[index] }
    var reserved: Bool { index == group.items.count - 1 }

    var blanks: String {
        if hideAll { return Array(repeating: group.japanese ? "＿" : "_", count: word.word.count).joined(separator: " ") }
        if group.japanese { return group.part + " ＿" }
        return Array(repeating: "_", count: word.word.count - group.part.count).joined(separator: " ") + " " + group.part
    }
    var rule: String {
        group.japanese ? "えをみて ローマ字で ぜんぶ うとう" : "Guess it. Type the whole word."
    }
    var nudge: String {
        group.japanese ? "はじめの もじは そのまま。うしろを かえよう。" : "Keep the ending. Change the beginning."
    }
    func guide(_ raw: String) -> WorksheetSession.Guidance {
        guard raw.utf8.count <= 64 else { return .erase }
        let value = raw.cleaned.lowercased()
        if accepts(value) { return .ready }
        if group.japanese {
            if let letter = KanaInput.match(value, reading: word.word).next { return .key(letter) }
            return .erase
        }
        guard word.keys.hasPrefix(value), let next = word.keys.dropFirst(value.count).first else { return .erase }
        return .key(next)
    }
    var publicLines: [String] {
        [PracticeCard.appName, "\(scene.icon)  \(word.picture)  \(scene.icon)", blanks, word.clue, rule]
    }
    func accepts(_ raw: String) -> Bool {
        guard raw.utf8.count <= 64 else { return false }
        let text = raw.cleaned.lowercased()
        return group.japanese ? KanaInput.check(text, reading: word.word) == .complete : text == word.word
    }
    var code: String? {
        guard !reserved else { return nil }
        let publicID = "KM1:\(id).\(hideAll ? 1 : 0).\(scene.rawValue)"
        let digest = SHA256.hash(data: Data(publicID.utf8)).prefix(10)
        return "KM1:" + digest.map { String(format: "%02X", $0) }.joined()
    }
    var message: String? {
        guard let code else { return nil }
        return (publicLines + [code]).joined(separator: "\n")
    }
    var alternatives: [Int] { group.outgoing.filter { $0 != index } }
}

struct WordBook: Codable, Equatable {
    struct Result: Codable, Equatable {
        var assisted = false
        var misses = 0
        var solved: PracticeDay?
        var independent: Bool { solved != nil && !assisted && misses == 0 }
    }
    let owner: UUID
    private(set) var records: [String: Result] = [:]
    private(set) var started: [String: PracticeDay] = [:]
    private(set) var retries: [String: PracticeDay] = [:]

    func valid(for child: UUID) -> Bool {
        guard child == owner, started.values.allSatisfy(\.valid), retries.values.allSatisfy(\.valid) else { return false }
        return records.values.allSatisfy { (0...9999).contains($0.misses) && ($0.solved?.valid ?? true) }
    }

    mutating func markWorld(_ key: String, correct: Bool, day: PracticeDay) {
        guard key.hasPrefix("world."), day.valid else { return }
        if correct {
            if records[key]?.solved == nil { records[key, default: Result()].solved = day }
            if let prior = retries[key], prior < day { retries[key] = nil }
        } else {
            if records[key]?.solved == nil {
                records[key, default: Result()].assisted = true
                let count = records[key]?.misses ?? 0
                records[key, default: Result()].misses = min(9999, count + 1)
            }
            retries[key] = day
        }
    }
    mutating func demonstrate(_ group: WordBank.Group, day: PracticeDay) {
        if started[group.id] == nil { started[group.id] = day }
        for word in group.examples where records[word.id]?.solved == nil {
            records[word.id, default: Result()].assisted = true
        }
    }
    func due(_ group: WordBank.Group, day: PracticeDay) -> Bool {
        guard let previous = records[group.lesson.id]?.solved else { return false }
        return day.valid && day > previous && records[group.test.id]?.solved == nil
    }
    func next(in groups: [WordBank.Group], day: PracticeDay) -> WordRiddle? {
        if let group = groups.first(where: { due($0, day: day) }) { return group.test }
        for group in groups {
            if let index = group.outgoing.first(where: { i in
                let item = WordRiddle(group: group, index: i)
                return retries[item.id].map { $0 < day } ?? false
            }) { return WordRiddle(group: group, index: index, hideAll: true) }
        }
        if let group = groups.first(where: { started[$0.id] != nil && records[$0.lesson.id]?.solved == nil }) {
            return group.lesson
        }
        if let group = groups.first(where: { started[$0.id] == nil && records[$0.lesson.id]?.solved == nil }) {
            return group.lesson
        }
        return nil
    }
    mutating func askForHelp(_ item: WordRiddle, day: PracticeDay) throws {
        guard day.valid, !item.reserved || due(item.group, day: day) else { throw WorksheetProblem.invalidSave }
        if records[item.id]?.solved == nil { records[item.id, default: Result()].assisted = true }
    }
    @discardableResult mutating func check(_ typed: String, on item: WordRiddle, day: PracticeDay) throws -> Bool {
        guard day.valid, !typed.cleaned.isEmpty, typed.utf8.count <= 64,
              !item.reserved || due(item.group, day: day) else { throw WorksheetProblem.invalidSave }
        let correct = item.accepts(typed)
        let key = item.id
        if records[key]?.solved == nil {
            if correct {
                records[key, default: Result()].solved = day
            } else {
                let count = records[key]?.misses ?? 0
                records[key, default: Result()].misses = min(9999, count + 1)
            }
        }
        if !item.reserved {
            if !correct { retries[key] = day }
            else if let prior = retries[key], prior < day { retries[key] = nil }
        }
        return correct
    }
}
