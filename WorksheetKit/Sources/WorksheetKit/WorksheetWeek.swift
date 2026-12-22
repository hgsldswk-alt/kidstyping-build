import Foundation

struct WorksheetSpeedSample: Codable, Equatable {
    let count: Int
    let seconds: Double

    init?(count: Int, elapsedSeconds: Double?) {
        guard let elapsedSeconds else { return nil }
        self.count = count
        self.seconds = elapsedSeconds
        guard isValid else { return nil }
    }

    var isValid: Bool { (1...720).contains(count) && seconds.isFinite && seconds >= 0.001 }
}

struct WorksheetDay: Equatable, Identifiable {
    let day: Date
    var id: Date { day }
    private(set) var attempts = 0
    private(set) var correct = 0
    private(set) var independent = 0
    private(set) var hinted = 0
    private(set) var measured = 0
    private var characters = 0.0
    private var seconds = 0.0

    init(day: Date) { self.day = day }

    var percent: Int? {
        guard attempts > 0 else { return nil }
        return Int((100 * Double(correct) / Double(attempts)).rounded())
    }

    var charactersPerMinute: Int? {
        guard measured > 0, seconds.isFinite, seconds > 0 else { return nil }
        return Int((60 * characters / seconds).rounded())
    }

    mutating func append(_ result: WorksheetSession.Result) {
        attempts += 1
        if result.usedHint { hinted += 1 }
        if result.correct {
            correct += 1
            if !result.usedHint { independent += 1 }
        }
        if let sample = result.speedSample, sample.isValid, !result.usedHint {
            measured += 1
            characters += Double(sample.count)
            seconds += sample.seconds
        }
    }
}

extension WorksheetSession {
    func week(ending now: Date, calendar: Calendar = .current) -> [WorksheetDay] {
        let today = calendar.startOfDay(for: now)
        var days: [WorksheetDay] = (0..<7).compactMap { offset in
            guard let d = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return WorksheetDay(day: calendar.startOfDay(for: d))
        }
        let index = Dictionary(days.indices.map { (PracticeDay(days[$0].day, calendar: calendar), $0) }, uniquingKeysWith: { first, _ in first })
        for result in results {
            if let i = index[result.localDay(in: calendar)] { days[i].append(result) }
        }
        return days
    }
}

#if os(iOS)
import SwiftUI

struct WorksheetWeekView: View {
    let deck: WorksheetSession
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    private var ja: Bool { locale.language.languageCode?.identifier == "ja" }
    private let ink = Color(red: 68/255.0, green: 8/255.0, blue: 0)
    private let green = Color(red: 83/255.0, green: 116/255.0, blue: 0)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(ja ? "このことばの さいきんの 7 日間" : "Last 7 days on this worksheet")
                        .font(.title2.bold()).accessibilityIdentifier("worksheet.weekHeader")
                    if deck.results.isEmpty {
                        Text(ja ? "れんしゅうすると ここに きろくが のこるよ" : "Practise a word to see your results here.")
                            .accessibilityIdentifier("worksheet.weekEmpty")
                    } else {
                        calendarRows
                    }
                    Text(ja ? "正解率はヒントありも含みます。速さは、問題が出てから答えるまでの時間と入力文字数から計算します。ヒントあり、計測できない回答、まとめて入力した場合は速さに含みません。" :
                         "Accuracy includes answers with hints. Speed uses the characters submitted and time from prompt to answer. Hinted, untimed and bulk entries are excluded from speed.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !deck.needsPractice.isEmpty {
                        Text(ja ? "いま れんしゅうしたい ことば" : "Words still to practise")
                            .font(.headline).foregroundStyle(green)
                        Text(deck.needsPractice.joined(separator: " · "))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("worksheet.weekWeak")
                    }
                }
                .padding(20).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .foregroundStyle(ink).background(Color(red: 1, green: 0.968, blue: 0.932).ignoresSafeArea())
            .navigationTitle(ja ? "きろく" : "Practice history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ja ? "閉じる" : "Done") { dismiss() }.accessibilityIdentifier("worksheet.weekClose")
                }
            }
        }
        .fontDesign(.rounded).tint(green)
    }

    private var calendarRows: some View {
        VStack(spacing: 14) {
            HStack {
                Text(ja ? "日づけ" : "Day").frame(maxWidth: .infinity, alignment: .leading)
                Text(ja ? "文字 / 分" : "Chars/min").frame(maxWidth: .infinity)
                Text(ja ? "正解率" : "Accuracy").frame(maxWidth: .infinity, alignment: .trailing)
            }.font(.subheadline.bold()).foregroundStyle(green)
            ForEach(deck.week(ending: Date())) { item in
                Divider()
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(item.day, format: .dateTime.month().day()).frame(maxWidth: .infinity, alignment: .leading)
                        Text(item.charactersPerMinute.map { String($0) } ?? "—").frame(maxWidth: .infinity)
                        Text(item.percent.map { "\($0)%" } ?? "—").frame(maxWidth: .infinity, alignment: .trailing)
                    }.font(.headline.monospacedDigit())
                    if item.attempts > 0 {
                        Text(ja ? "ひとりで正解 \(item.independent) / \(item.attempts) ・ ヒント \(item.hinted)" :
                            "Without help \(item.independent) / \(item.attempts) · Hints \(item.hinted)")
                            .font(.footnote).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("worksheet.weekSummary")
                    }
                }
            }
        }.padding(16).background(.white, in: RoundedRectangle(cornerRadius: 22))
    }
}
#endif
