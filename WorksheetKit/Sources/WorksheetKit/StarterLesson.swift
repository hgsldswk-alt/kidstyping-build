import Foundation

enum StarterCourse: String, CaseIterable {
    case keys, jaAnimals, jaSchool, jaNature, enAnimals, enSchool, enRiddles

    static func choices(japanese: Bool) -> [Self] {
        japanese ? [.jaAnimals, .jaSchool, .jaNature] : [.enAnimals, .enSchool, .enRiddles]
    }

    var kind: StudyKind {
        switch self {
        case .jaAnimals, .jaSchool, .jaNature: return .reading
        case .enRiddles: return .spelling
        default: return .typing
        }
    }

    var title: String {
        switch self {
        case .keys: return "F · J"
        case .jaAnimals: return "どうぶつ"
        case .jaSchool: return "まなび"
        case .jaNature: return "しぜん"
        case .enAnimals: return "Animals"
        case .enSchool: return "At school"
        case .enRiddles: return "Guess the word"
        }
    }

    var rows: [String] {
        switch self {
        case .keys: return ["f", "j", "fj", "jf", "ff", "jj"]
        case .jaAnimals: return ["犬\tいぬ", "猫\tねこ", "鳥\tとり", "馬\tうま", "牛\tうし", "魚\tさかな"]
        case .jaSchool: return ["本\tほん", "机\tつくえ", "先生\tせんせい", "学校\tがっこう", "教室\tきょうしつ", "友達\tともだち"]
        case .jaNature: return ["山\tやま", "川\tかわ", "空\tそら", "海\tうみ", "雨\tあめ", "花\tはな"]
        case .enAnimals: return ["dog", "cat", "bird", "horse", "cow", "fish"]
        case .enSchool: return ["book", "pen", "desk", "chair", "ruler", "bag"]
        case .enRiddles: return ["A pet that barks\tdog", "A pet that meows\tcat", "A rainbow has seven of these\tcolors",
                                   "A yellow fruit you peel (starts with b)\tbanana", "A day after Friday\tsaturday", "A baby dog\tpuppy"]
        }
    }
}

struct StarterLesson: Equatable, Hashable {
    enum Part: String { case all, a, b }
    let course: StarterCourse
    let part: Part

    init(_ course: StarterCourse, part: Part = .all) {
        self.course = course
        self.part = part
    }

    init?(key: String) {
        let fields = key.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count == 3, fields[0] == "v1",
              let course = StarterCourse(rawValue: String(fields[1])),
              let part = Part(rawValue: String(fields[2])) else { return nil }
        self.init(course, part: part)
    }

    var key: String { "v1.\(course.rawValue).\(part.rawValue)" }
    var title: String {
        course.title + (part == .all ? "" : (part == .a ? " · A" : " · B"))
    }
    var rows: [String] {
        switch part {
        case .all: return course.rows
        case .a: return Array(course.rows.prefix(3))
        case .b: return Array(course.rows.suffix(3))
        }
    }
    func sheet() throws -> Worksheet {
        try WorksheetDraft(paste: rows.joined(separator: "\n"), kind: course.kind).confirmed()
    }
}
