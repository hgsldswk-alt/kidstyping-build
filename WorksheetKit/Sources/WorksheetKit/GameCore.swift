import Foundation

struct TypingTarget: Equatable {
    let word: String
    let language: String
    var raw = false
    var layout: KeyboardLayout { KeyboardLayout.forLanguage(language) }

    enum Step: Equatable { case next(Character?), complete, wrong }

    func step(_ typed: String) -> Step {
        if language == "ja" && !raw {
            let result = KanaInput.match(typed, reading: word)
            switch result.state {
            case .complete: return .complete
            case .incorrect: return .wrong
            case .incomplete: return .next(result.next)
            }
        }
        let keys = raw ? Array(word) : (language == "ko" ? Hangul.keystrokes(word) : fold(word))
        let pressed = raw || language == "ko" ? Array(typed) : fold(typed)
        guard pressed.count <= keys.count, Array(keys.prefix(pressed.count)) == pressed else { return .wrong }
        return pressed.count == keys.count ? .complete : .next(keys[pressed.count])
    }

    private func fold(_ text: String) -> [Character] {
        text.lowercased().flatMap { c -> [Character] in
            if layout.position(of: c) != nil || !c.isLetter { return c == "’" || c == "‘" ? ["'"] : [c] }
            if c == "ß" { return ["s", "s"] }
            return Array(String(c).folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX")))
        }
    }
}

extension TypingTarget {
    var canonicalKeys: [Character] {
        var typed = ""
        while case .next(let key?) = step(typed), typed.count < 120 { typed.append(key) }
        return step(typed) == .complete ? Array(typed) : []
    }
}

struct GameProgress: Codable, Equatable {
    var version = 1
    var interfaceLanguage = "ja"
    var practiceLanguage = "en"
    var partner: String?
    var stars: [String: Int] = [:]
    var food = 0
    var fed = 0
    var collected: Set<String> = []
    var keyStats: [String: KeyStat] = [:]
    var practiceSeconds: [String: Int] = [:]
    var reviewAsked: Bool?
    var milestonesShown: [String]?

    var clearedStages: Int { stars.values.filter { $0 > 0 }.count }

    func milestone(today: Date) -> Milestone? {
        let seen = Set(milestonesShown ?? [])
        if evolution > 0, !seen.contains("evo\(evolution)") { return .evolved(evolution) }
        let s = streak(today: today)
        if s > 0, s % 7 == 0, !seen.contains("streak\(s)") { return .streak(s) }
        return nil
    }

    struct KeyStat: Codable, Equatable {
        var hits = 0
        var misses = 0
        var accuracy: Double { hits + misses == 0 ? 0 : Double(hits) / Double(hits + misses) }
    }

    static let evolveAt = [0, 120, 400, 900]
    static let foodPerNewStar = 10
    static let foodPerReplay = 2

    var evolution: Int { Self.evolveAt.lastIndex { fed >= $0 } ?? 0 }
    var foodToNextEvolution: Int? { Self.evolveAt.first { $0 > fed }.map { $0 - fed } }

    mutating func record(key: Character, correct: Bool) {
        var s = keyStats[String(key), default: KeyStat()]
        if correct { s.hits += 1 } else { s.misses += 1 }
        keyStats[String(key)] = s
    }

    static func stars(typed: Int, misses: Int, seconds: Int) -> Int {
        guard typed > 0 else { return 0 }
        let accurate = Double(typed) / Double(typed + misses) >= 0.9
        let fast = seconds > 0 && Double(typed) * 60 / Double(seconds) >= 40
        return 1 + (accurate ? 1 : 0) + (accurate && fast ? 1 : 0)
    }

    @discardableResult
    mutating func finish(stage: String, cards: [String], typed: Int, misses: Int, seconds: Int, day: String) -> (stars: Int, food: Int) {
        let earned = Self.stars(typed: typed, misses: misses, seconds: seconds)
        let before = stars[stage] ?? 0
        let gain = earned > before ? (earned - before) * Self.foodPerNewStar : (earned > 0 ? Self.foodPerReplay : 0)
        if earned > before { stars[stage] = earned }
        food += gain
        collected.formUnion(cards)
        practiceSeconds[day, default: 0] += max(0, seconds)
        return (earned, gain)
    }

    mutating func feed(_ amount: Int) -> Bool {
        guard amount > 0, amount <= food else { return false }
        food -= amount
        fed += amount
        return true
    }

    func streak(today: Date, calendar: Calendar = .current) -> Int {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        var day = today
        if (practiceSeconds[f.string(from: day)] ?? 0) == 0, let y = calendar.date(byAdding: .day, value: -1, to: day) { day = y }
        var count = 0
        while (practiceSeconds[f.string(from: day)] ?? 0) > 0, count < 3650 {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}

enum Milestone: Equatable, Identifiable {
    case evolved(Int)
    case streak(Int)

    var id: String {
        switch self {
        case .evolved(let n): return "evo\(n)"
        case .streak(let n): return "streak\(n)"
        }
    }
}

enum Island: Int, CaseIterable, Codable {
    case home, top, bottom, numbers, symbols, longText

    static func of(_ key: Character, layout: KeyboardLayout) -> Island? {
        if let p = layout.position(of: key) { return [Island.top, .home, .bottom][p.row] }
        if key.isNumber { return .numbers }
        if key == " " { return .longText }
        if "!?'-,.;:".contains(key) { return .symbols }
        return nil
    }

    func allows(_ key: Character, _ layout: KeyboardLayout) -> Bool {
        (Island.of(key, layout: layout)?.rawValue ?? Int.max) <= rawValue
    }

    func adds(_ key: Character, _ layout: KeyboardLayout) -> Bool { Island.of(key, layout: layout) == self }

    func words(world: World, language: String) -> [(id: String, word: String)] {
        let layout = KeyboardLayout.forLanguage(language)
        var out: [(String, String)] = []
        for card in world.cards.sorted(by: { ($0.level, $0.id) < ($1.level, $1.id) }) {
            let word = card.term(language, "")
            let keys = TypingTarget(word: word, language: language).canonicalKeys
            if !keys.isEmpty, keys.allSatisfy({ allows($0, layout) }), keys.contains(where: { adds($0, layout) }) {
                out.append((card.id, word))
            }
        }
        if self == .home {
            let home = (Self.homeWords[language] ?? []).enumerated().map { ("home.\(language).\($0.offset)", $0.element) }
            out.insert(contentsOf: Self.homeDrills(layout) + home, at: 0)
        }
        if self == .numbers {
            out.insert(contentsOf: Self.numberDrills.enumerated().map { ("drill.num.\($0.offset)", $0.element) }, at: 0)
        }
        if self == .longText {
            let phrases = Self.phrases[language] ?? Self.phrases["en"] ?? []
            out.insert(contentsOf: phrases.enumerated().map { ("phrase.\(language).\($0.offset)", $0.element) }, at: 0)
        }
        if self == .symbols {
            let drills = Self.symbolDrills.filter { $0.allSatisfy { c in layout.position(of: c) != nil || c.isNumber || "!?'-,.;:".contains(c) } }
            out.insert(contentsOf: drills.enumerated().map { ("drill.sym.\($0.offset)", $0.element) }, at: 0)
        }
        return out
    }

    static let phrases: [String: [String]] = [
        "ja": ["おはよう ございます", "ありがとう ございます", "いって きます", "ただいま かえりました", "また あした", "いただきます"],
        "en": ["good morning", "thank you", "see you soon", "i like cats", "let us play", "time to read"],
        "es": ["buenos dias", "muchas gracias", "hasta luego", "me gusta leer", "vamos a jugar", "hola amigo"],
        "fr": ["bonjour mon ami", "merci beaucoup", "a bientot", "on va jouer", "bonne nuit", "le chat dort"],
        "de": ["guten morgen", "vielen dank", "bis bald", "wir spielen", "gute nacht", "ich lese gern"],
        "ko": ["안녕 하세요", "고맙 습니다", "또 만나요", "같이 놀자", "잘 자요", "책을 읽어요"]
    ]

    static let numberDrills = ["1234", "7890", "5656", "1357", "2468", "1010", "2026", "365", "100", "250", "1999", "4321",
                               "12", "31", "777", "808", "5050", "9876"]
    static let symbolDrills = ["a.b", "a,b", "c-d", "ok.", "yes.", "no,", "e-mail", "a-z", "x.y.z", "re-do",
                               "1.5", "3,14", "1-2", "10.5", "2,5", "9-1", "0.25", "7,5"]

    static func homeDrills(_ layout: KeyboardLayout) -> [(id: String, word: String)] {
        let row = Array(layout.rows[1].filter { $0.isLetter })
        guard row.count >= 9 else { return [] }
        let left = String(row[0..<4]), right = String(row[6..<min(row.count, 10)])
        var drills: [String] = []
        for (a, b) in [(3, 6), (2, 7), (1, 8), (4, 5)] {
            drills.append(String(repeating: String([row[a], row[b]]), count: 2))
        }
        drills += [left, right, left + right, String(left.reversed()), String(right.reversed()),
                   String([row[3], row[4], row[3], row[4]]), String([row[6], row[5], row[6], row[5]])]
        return drills.enumerated().map { ("drill.\($0.offset)", $0.element) }
    }

    static let homeWords: [String: [String]] = [
        "en": ["ask", "dad", "sad", "add", "all", "fall", "hall", "flag", "glass", "salad", "flask", "half"],
        "es": ["sala", "hada", "falda", "salsa", "gala", "alas", "gasa"],
        "de": ["das", "Glas", "Hals", "Fass", "Gas", "Saal", "Öl", "lag"],
        "ja": ["あさ", "あか", "かさ", "はは", "さか", "ささ"],
        "ko": ["나라", "하나", "아이", "오리", "머리", "오이", "이마", "어머니", "할머니"]
    ]

    static let wordsPerStage = 6

    func stages(world: World, language: String) -> [[(id: String, word: String)]] {
        let all = words(world: world, language: language)
        return stride(from: 0, to: all.count, by: Self.wordsPerStage).map { Array(all[$0..<min(all.count, $0 + Self.wordsPerStage)]) }
    }

    func stageID(_ stage: Int) -> String { "island\(rawValue).stage\(stage)" }

    func isOpen(stage: Int, progress: GameProgress, stagesInPrevious: Int) -> Bool {
        if self == .home && stage == 0 { return true }
        let previous: String
        if stage > 0 { previous = stageID(stage - 1) }
        else { previous = (Island(rawValue: rawValue - 1) ?? .home).stageID(max(0, stagesInPrevious - 1)) }
        return (progress.stars[previous] ?? 0) > 0
    }
}
