import Foundation

public enum WorksheetProblem: Error, Equatable {
    case empty, tooLarge, tooManyColumns, missingPrompt, missingAnswer, invalidReading
    case missingClue, duplicate(Int), ambiguousPrompt(Int), notReviewed, finished, invalidSave
}

public enum StudyKind: String, Codable {
    case reading, spelling, typing
}

extension String {
    var cleaned: String {
        precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    var kana: String {
        String(String.UnicodeScalarView(cleaned.unicodeScalars.map { scalar -> UnicodeScalar in
            if (0x30A1...0x30F6).contains(scalar.value),
               let hira = UnicodeScalar(scalar.value - 0x60) { return hira }
            return scalar
        }))
    }

    var isReading: Bool {
        let symbols = kana.unicodeScalars
        return symbols.contains { (0x3041...0x3096).contains($0.value) } &&
            symbols.allSatisfy { (0x3041...0x3096).contains($0.value) || $0 == "ー" || $0 == " " }
    }

    func key(_ kind: StudyKind) -> String {
        kind == .reading ? kana : cleaned.lowercased()
    }
}

public struct WorksheetRow: Equatable {
    public let line: Int
    public var cue: String
    public var answer: String
    public var selected: Bool
    public var extraColumns: [String]

    public init(line: Int, cue: String, answer: String, selected: Bool = true, extraColumns: [String] = []) {
        self.line = line
        self.cue = cue
        self.answer = answer
        self.selected = selected
        self.extraColumns = extraColumns
    }
}

public struct WorksheetDraft {
    public let kind: StudyKind
    public var rows: [WorksheetRow]

    public init(kind: StudyKind) {
        self.kind = kind
        self.rows = []
    }

    public init(paste: String, kind: StudyKind) throws {
        guard paste.utf8.count <= 128 * 1024 else { throw WorksheetProblem.tooLarge }
        self.kind = kind
        self.rows = []
        let lines = paste.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines)
        for (index, raw) in lines.enumerated() where !raw.cleaned.isEmpty {
            let normalized = raw.precomposedStringWithCompatibilityMapping
                .replacingOccurrences(of: #"^ *([0-9]{1,3}[.、)] +|[0-9]{1,3}[、)]|[•●・] *)"#,
                                      with: "", options: .regularExpression)
            var cells = normalized.components(separatedBy: "\t").map { $0.cleaned }
            if cells.count > 2, cells[0].range(of: #"^[0-9]{1,3}[.)]?$"#, options: .regularExpression) != nil {
                cells.removeFirst()
            }
            if cells.count == 1, kind == .reading {
                let text = cells[0]
                if text.hasSuffix(")"), let open = text.lastIndex(of: "(") {
                    cells = [String(text[..<open]).cleaned, String(text[text.index(after: open)...].dropLast()).cleaned]
                } else if let divider = text.lastIndex(of: " ") {
                    let reading = String(text[text.index(after: divider)...])
                    if reading.isReading { cells = [String(text[..<divider]).cleaned, reading] }
                }
            }
            let first = cells[0]
            let cue: String
            let answer: String
            if cells.count >= 2 {
                cue = first
                answer = cells[1]
            } else {
                switch kind {
                case .reading: cue = first; answer = first.isReading ? first.kana : ""
                case .typing: cue = first; answer = first
                case .spelling: cue = ""; answer = first
                }
            }
            rows.append(WorksheetRow(line: index + 1, cue: cue, answer: answer,
                                     extraColumns: Array(cells.dropFirst(2))))
        }
        guard rows.count <= 500 else { throw WorksheetProblem.tooLarge }
        guard !rows.isEmpty else { throw WorksheetProblem.empty }
    }

    public func problems() -> [Int: WorksheetProblem] {
        var seen: [String: (Int, String)] = [:]
        var errors: [Int: WorksheetProblem] = [:]
        for row in rows where row.selected {
            let cue = row.cue.cleaned, answer = row.answer.key(kind)
            let cueKey = cue.lowercased()
            if row.extraColumns.contains(where: { !$0.cleaned.isEmpty }) { errors[row.line] = .tooManyColumns }
            else if answer.isEmpty { errors[row.line] = .missingAnswer }
            else if cue.isEmpty { errors[row.line] = kind == .spelling ? .missingClue : .missingPrompt }
            else if cue.count > 120 || answer.count > 120 { errors[row.line] = .tooLarge }
            else if kind == .reading && (!answer.isReading || !KanaInput.supports(answer)) { errors[row.line] = .invalidReading }
            else if kind == .spelling && cueKey == answer { errors[row.line] = .missingClue }
            else if let old = seen[cueKey] {
                errors[row.line] = old.1 == answer ? .duplicate(old.0) : .ambiguousPrompt(old.0)
            } else { seen[cueKey] = (row.line, answer) }
        }
        return errors
    }

    public func confirmed() throws -> Worksheet {
        guard problems().isEmpty else { throw WorksheetProblem.notReviewed }
        let included = rows.filter(\.selected)
        guard !included.isEmpty else { throw WorksheetProblem.empty }
        return Worksheet(kind: kind, items: included.map {
            Worksheet.Item(cue: $0.cue.cleaned, answer: $0.answer.cleaned)
        })
    }
}

public struct Worksheet: Codable, Equatable {
    public struct Item: Codable, Equatable {
        public let cue: String
        fileprivate let answer: String
    }
    public let kind: StudyKind
    public let items: [Item]
}

struct PracticeDay: Codable, Equatable, Hashable, Comparable {
    let year: Int
    let month: Int
    let day: Int

    init(_ date: Date, calendar: Calendar) {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        let parts = local.dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 0
        month = parts.month ?? 0
        day = parts.day ?? 0
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    var valid: Bool {
        guard (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else { return false }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let date = cal.date(from: DateComponents(year: year, month: month, day: day)) else { return false }
        return Self(date, calendar: cal) == self
    }
}

public struct WorksheetSession: Codable, Equatable {
    public struct Result: Codable, Equatable {
        public let index: Int
        public let correct: Bool
        public let usedHint: Bool
        public let day: Date
        let practiceDay: PracticeDay?

        func localDay(in calendar: Calendar) -> PracticeDay {
            practiceDay ?? PracticeDay(day, calendar: calendar)
        }

        fileprivate let fromReplay: Bool?
        let speedSample: WorksheetSpeedSample?
    }

    public let sheet: Worksheet
    public private(set) var pending: [Int]
    public private(set) var roundTotal: Int
    public private(set) var results: [Result]
    public private(set) var hintShown: Bool
    private var replaying: Bool?

    public init(_ sheet: Worksheet) {
        self.sheet = sheet
        self.pending = Array(sheet.items.indices)
        self.roundTotal = sheet.items.count
        self.results = []
        self.hintShown = false
    }

    public var prompt: String? {
        pending.first.map { sheet.items[$0].cue }
    }

    public mutating func requestHint() throws -> String {
        guard let index = pending.first else { throw WorksheetProblem.finished }
        hintShown = true
        if sheet.kind == .reading, let letter = KanaInput.firstHint(for: sheet.items[index].answer) {
            return letter
        }
        return String(sheet.items[index].answer.prefix(1))
    }

    enum Guidance: Equatable {
        case key(Character), erase, ready, system(Character)
    }

    func guidance(for input: String) -> Guidance? {
        guard hintShown, let index = pending.first else { return nil }
        let answer = sheet.items[index].answer.key(sheet.kind)
        if input.key(sheet.kind) == answer { return .ready }
        if input.count > 720 { return .erase }
        let next: Character
        if sheet.kind == .reading {
            let match = KanaInput.match(input, reading: answer)
            if match.state == .complete { return .ready }
            if let key = match.next {
                next = key
            } else {
                let partial = input.kana
                guard !partial.isEmpty, answer.hasPrefix(partial),
                      let key = answer.dropFirst(partial.count).first else { return .erase }
                return .system(key)
            }
        } else {
            let normalized = input.precomposedStringWithCompatibilityMapping.lowercased()
                .replacingOccurrences(of: #"^\s+"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            guard answer.hasPrefix(normalized),
                  let letter = answer.dropFirst(normalized.count).first else { return .erase }
            next = letter
        }
        if next == " " || next == "'" || FingerKeyboard.finger(next) != nil { return .key(next) }
        return .system(next)
    }

    public func readingProgress(_ input: String) -> KanaInput.State? {
        guard sheet.kind == .reading, let index = pending.first else { return nil }
        return KanaInput.check(input, reading: sheet.items[index].answer)
    }

    @discardableResult public mutating func answer(_ input: String, now: Date, calendar: Calendar = .current,
                                           elapsedSeconds: Double? = nil) throws -> Bool {
        guard let index = pending.first else { throw WorksheetProblem.finished }
        guard !input.cleaned.isEmpty else { throw WorksheetProblem.missingAnswer }
        let ok = input.key(sheet.kind) == sheet.items[index].answer.key(sheet.kind) ||
            readingProgress(input) == .complete
        results.append(Result(index: index, correct: ok, usedHint: hintShown,
                              day: calendar.startOfDay(for: now),
                              practiceDay: PracticeDay(now, calendar: calendar), fromReplay: replaying,
                              speedSample: hintShown ? nil : WorksheetSpeedSample(
                                count: input.cleaned.count, elapsedSeconds: elapsedSeconds)))
        pending.removeFirst()
        hintShown = false
        return ok
    }

    public var independentCorrect: Int { results.filter { $0.correct && !$0.usedHint }.count }

    public var roundAnswered: Int { roundTotal - pending.count }

    public var roundIndependentCorrect: Int {
        results.suffix(roundAnswered).filter { $0.correct && !$0.usedHint }.count
    }

    private var reviewDays: [Int: Result] {
        var days = [Int: Result]()
        for attempt in results {
            if attempt.fromReplay == true, days[attempt.index] != nil { continue }
            if !attempt.correct || attempt.usedHint { days[attempt.index] = attempt }
            else { days.removeValue(forKey: attempt.index) }
        }
        return days
    }

    public var needsPractice: [String] {
        let days = reviewDays
        return sheet.items.indices.filter { days[$0] != nil }.map { sheet.items[$0].cue }
    }

    public func resumingSameList(_ incoming: Worksheet) -> Self? {
        guard sheet.kind == incoming.kind, sheet.items.count == incoming.items.count else { return nil }
        for (old, new) in zip(sheet.items, incoming.items) {
            guard old.cue.cleaned == new.cue.cleaned,
                  old.answer.key(sheet.kind) == new.answer.key(sheet.kind) else { return nil }
        }
        var copy = self
        if copy.pending.isEmpty { copy.startFullPractice() }
        return copy
    }

    @discardableResult public mutating func startFullPractice() -> Bool {
        guard pending.isEmpty, !sheet.items.isEmpty else { return false }
        pending = Array(sheet.items.indices)
        roundTotal = pending.count
        hintShown = false
        replaying = true
        return true
    }

    public mutating func startReview(now: Date, calendar: Calendar = .current) {
        guard pending.isEmpty else { return }
        let day = PracticeDay(now, calendar: calendar)
        let days = reviewDays
        let due = sheet.items.indices.reversed().filter { i in
            guard let last = days[i] else { return false }
            return last.localDay(in: calendar) < day
        }
        guard !due.isEmpty else { return }
        pending = due
        roundTotal = pending.count
        hintShown = false
        replaying = false
    }

    public func save(to url: URL) throws {
        let data = try JSONEncoder().encode(self)
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
    }

    public static func load(from url: URL) throws -> Self {
        let saved = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        try saved.validate()
        return saved
    }

    func validate() throws {
        let saved = self
        let valid = saved.sheet.items.indices
        guard !valid.isEmpty, valid.count <= 500,
              (1...valid.count).contains(saved.roundTotal), saved.pending.count <= saved.roundTotal,
              saved.roundAnswered <= saved.results.count,
              saved.pending.allSatisfy({ valid.contains($0) }),
              saved.results.allSatisfy({ valid.contains($0.index) && ($0.speedSample?.isValid ?? true)
                && (!$0.usedHint || $0.speedSample == nil) && ($0.practiceDay?.valid ?? true) }),
              Set(saved.pending).count == saved.pending.count,
              !saved.pending.isEmpty || !saved.hintShown else { throw WorksheetProblem.invalidSave }
        var draft = WorksheetDraft(kind: sheet.kind)
        draft.rows = sheet.items.enumerated().map { i, item in
            WorksheetRow(line: i + 1, cue: item.cue, answer: item.answer)
        }
        guard (try? draft.confirmed()) == sheet else { throw WorksheetProblem.invalidSave }
        let completed = results.suffix(roundAnswered).map(\.index)
        guard Set(completed + pending).count == roundTotal else { throw WorksheetProblem.invalidSave }
    }
}
