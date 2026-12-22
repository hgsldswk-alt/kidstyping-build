import Foundation

struct World: Codable {
    static let languages = ["zh", "en", "ja", "es", "fr", "de", "ko"]
    struct Card: Identifiable, Codable, Equatable {
        let id: String
        let level: Int
        let icon: String
        let terms: [String:String]
        let fact: String
        func term(_ lang: String, _ region: String) -> String {
            terms[lang + "-" + region] ?? terms[lang] ?? ""
        }
        func accepts(_ input: String, _ lang: String, _ region: String) -> Bool {
            func key(_ s: String) -> String {
                s.cleaned.lowercased().replacingOccurrences(of: "’", with: "'")
            }
            let expected = term(lang, region)
            return !expected.isEmpty && input.utf8.count <= 240 && key(input) == key(expected)
        }
        func scoreKey(_ lang: String, _ region: String, _ mode: Int) -> String {
            let variant = terms[lang + "-" + region] != nil ? "-" + region : ""
            return "world." + id + "." + lang + variant + "." + String(mode)
        }
    }
    let version: Int
    let topics: [String]
    let cards: [Card]
    static func bundled() throws -> Self {
        guard let url = Bundle.module.url(forResource: "World", withExtension: "json") else { throw WorksheetProblem.invalidSave }
        let world = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard world.version > 0, world.topics.count == 9, Set(world.cards.map(\.id)).count == world.cards.count,
              world.cards.allSatisfy({ item in
                  (0...8).contains(item.level) && !item.fact.isEmpty && !item.icon.isEmpty &&
                    languages.allSatisfy { !item.term($0, "").isEmpty }
              }), (0...8).allSatisfy({ level in world.cards.filter { $0.level == level }.count >= 3 })
        else { throw WorksheetProblem.invalidSave }
        return world
    }
}

#if os(iOS)
import SwiftUI
import AVFoundation

struct WorldLesson: View {
    let library: WorksheetLibrary
    let child: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var book: WordBook?
    @State private var atlas: World?
    @State private var lang = "en"
    @State private var region = Locale.current.region?.identifier ?? ""
    @State private var stage = 0
    @State private var mode = 0
    @State private var card: World.Card?
    @State private var choices: [World.Card] = []
    @State private var typed = ""
    @State private var feedback = ""
    @State private var solved = false
    @State private var assisted = false
    @State private var heard = false
    @State private var speech = AVSpeechSynthesizer()
    private var today: PracticeDay { PracticeDay(Date(), calendar: .current) }
    private var section: [World.Card] { atlas?.cards.filter { $0.level == stage } ?? [] }
    private let levels = ["幼儿园小班","幼儿园中班","幼儿园大班","一年级","二年级","三年级","四年级","五年级","六年级"]
    private let names = ["中文","English","日本語","Español","Français"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let atlas, let book {
                        Picker("学习阶段", selection: $stage) {
                            ForEach(0..<9, id: \.self) { i in Text(levels[i] + " · " + atlas.topics[i]).tag(i) }
                        }.pickerStyle(.menu)
                        HStack {
                            Picker("语言", selection: $lang) {
                                ForEach(0..<5, id: \.self) { i in Text(names[i]).tag(World.languages[i]) }
                            }
                            Picker("地区用词", selection: $region) {
                                Text("通用").tag("")
                                ForEach(["US","GB","CN","JP","MX","ES","FR"], id: \.self) { code in
                                    Text(Locale.current.localizedString(forRegionCode: code) ?? code).tag(code)
                                }
                            }
                        }
                        Picker("练法", selection: $mode) {
                            Text("听词选图").tag(0)
                            Text("看图认词").tag(1)
                            Text("看图打字").tag(2)
                        }.pickerStyle(.segmented)
                        if let card { exercise(card) }
                        let count = section.filter { book.records[$0.scoreKey(lang, region, mode)]?.solved != nil }.count
                        Text("本组练过 \(count) / \(section.count) · 讲解为中文").font(.footnote)
                    }
                    if !feedback.isEmpty { Text(feedback).accessibilityIdentifier("worksheet.worldNotice") }
                }.padding().frame(maxWidth: 600).frame(maxWidth: .infinity)
            }
            .navigationTitle("探索小百科")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }
        .onAppear {
            if !["US","GB","CN","JP","MX","ES","FR"].contains(region) { region = "" }
            do { atlas = try World.bundled(); book = try library.game(for: child); pick() }
            catch { feedback = "打不开进度或词库，请返回重试。" }
        }
        .onDisappear { speech.stopSpeaking(at: .immediate) }
        .onChange(of: stage) { _, n in mode = n < 3 ? 0 : n < 5 ? 1 : 2; pick() }
        .onChange(of: lang) { _,_ in pick() }
        .onChange(of: mode) { _,_ in pick() }
        .onChange(of: region) { _,_ in pick() }
    }

    @ViewBuilder private func exercise(_ item: World.Card) -> some View {
        if mode != 0 || solved {
            Text(item.icon).font(.system(size: 72)).accessibilityHidden(true)
        }
        if solved {
            Text(item.term(lang,region)).font(.largeTitle.bold())
            Text(item.fact).font(.title3).multilineTextAlignment(.center)
            Button("下一题") { pick() }.buttonStyle(.borderedProminent).accessibilityIdentifier("worksheet.worldNext")
        } else {
            if mode == 0 {
                Button("听一听") { speak(item) }.buttonStyle(.borderedProminent).accessibilityIdentifier("worksheet.worldSpeak")
            }
            if mode == 2 {
                TextField("输入词语", text: $typed).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .textFieldStyle(.roundedBorder).onSubmit { submit(item) }
                Button("核对") { submit(item) }.buttonStyle(.borderedProminent).disabled(typed.cleaned.isEmpty)
            } else {
                ForEach(choices) { option in
                    Button { grade(item, option.id == item.id) } label: {
                        Text(mode == 0 ? option.icon : option.term(lang,region))
                            .font(mode == 0 ? .largeTitle : .title2).frame(maxWidth: .infinity, minHeight: 48)
                    }.buttonStyle(.bordered).disabled(mode == 0 && !heard)
                }
            }
            Button("不会，先学这个词") {
                if record(item, false) { assisted = true; feedback = item.term(lang,region) }
            }
        }
    }
    private func speak(_ item: World.Card) {
        let locale = ["zh":"zh-CN","en":region == "GB" ? "en-GB":"en-US","ja":"ja-JP",
                      "es":region == "MX" ? "es-MX":"es-ES","fr":"fr-FR"][lang] ?? "en-US"
        guard let voice = AVSpeechSynthesisVoice(language: locale) else {
            feedback = "没有可用语音，请切换到看图认词。"; return
        }
        speech.stopSpeaking(at: .immediate)
        let line = AVSpeechUtterance(string: item.term(lang,region))
        line.voice = voice; line.rate = 0.42; speech.speak(line); heard = true
    }
    private func submit(_ item: World.Card) {
        if !typed.cleaned.isEmpty && !solved { grade(item, item.accepts(typed,lang,region)) }
    }
    private func record(_ item: World.Card, _ ok: Bool) -> Bool {
        guard let prior = book, card?.id == item.id, !solved else { return false }
        var updated = prior
        updated.markWorld(item.scoreKey(lang,region,mode), correct: ok, day: today)
        do { try library.saveGame(updated, replacing: prior); book = updated; return true }
        catch { feedback = "保存失败，原进度已保留，请重开。"; return false }
    }
    private func grade(_ item: World.Card, _ ok: Bool) {
        guard record(item,ok) else { return }
        if ok { solved = true; feedback = assisted ? "跟着提示完成" : "答对了！" }
        else { assisted = true; feedback = "再试一次，也可以先看提示。" }
    }
    private func pick() {
        speech.stopSpeaking(at: .immediate)
        guard let book else { return }
        let list = section
        let rest = list.filter { $0.id != card?.id }
        let due = list.first { book.retries[$0.scoreKey(lang,region,mode)].map { $0 < today } ?? false }
        let fresh = list.first { book.records[$0.scoreKey(lang,region,mode)]?.solved == nil }
        card = due ?? fresh ?? rest.randomElement()
        if let card { choices = (Array(list.filter { $0.id != card.id }.shuffled().prefix(2)) + [card]).shuffled() }
        feedback = ""; typed = ""; solved = false; assisted = false; heard = false
    }
}
#endif