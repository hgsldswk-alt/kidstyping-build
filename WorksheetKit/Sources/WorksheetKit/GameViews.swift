import Combine
import StoreKit
import SwiftUI
import UIKit


enum GameArt {
    static func has(_ name: String) -> Bool { UIImage(named: "kp_" + name, in: .module, with: nil) != nil }

    static func image(_ name: String) -> Image {
        if let ui = UIImage(named: "kp_" + name, in: .module, with: nil) { return Image(uiImage: ui) }
        return Image(systemName: "questionmark.square.dashed")
    }

    static let cream = Color(red: 0.99, green: 0.96, blue: 0.91)
    static let olive = Color(red: 0.36, green: 0.47, blue: 0.07)
    static let leaf = Color(red: 0.85, green: 0.92, blue: 0.72)
    static let pink = Color(red: 0.98, green: 0.80, blue: 0.85)
    static let ink = Color(red: 0.29, green: 0.20, blue: 0.13)

    static func finger(_ f: FingerKeyboard.Finger?) -> Color {
        switch f {
        case .little: return Color(red: 247 / 255, green: 179 / 255, blue: 194 / 255)
        case .ring: return Color(red: 246 / 255, green: 215 / 255, blue: 118 / 255)
        case .middle: return Color(red: 169 / 255, green: 208 / 255, blue: 242 / 255)
        case .index: return Color(red: 197 / 255, green: 222 / 255, blue: 126 / 255)
        default: return .white
        }
    }
}

enum Partner: String, CaseIterable {
    case shiba, cat, panda, rabbit
    var forms: [String] {
        switch self {
        case .shiba: return ["shiba1", "shiba2", "shiba3", "shiba4"]
        case .cat: return GameArt.has("cat1") ? ["cat1", "cat2", "cat3", "cat4"] : ["f1", "f1", "f1", "f1"]
        case .panda: return GameArt.has("panda1") ? ["panda1", "panda2", "panda3", "panda4"] : ["f2", "f2", "f2", "f2"]
        case .rabbit: return GameArt.has("rabbit1") ? ["rabbit1", "rabbit2", "rabbit3", "rabbit4"] : ["f3", "f3", "f3", "f3"]
        }
    }
    func art(_ evolution: Int) -> Image { GameArt.image(forms[min(evolution, forms.count - 1)]) }

    static func scale(_ evolution: Int) -> CGFloat { [0.62, 0.78, 0.9, 1.0][max(0, min(evolution, 3))] }
}

struct GameText {
    let ja: Bool
    func callAsFunction(_ jaText: String, _ en: String) -> String { ja ? jaText : en }
}

@MainActor
final class GameStore: ObservableObject {
    @Published var progress: GameProgress
    @Published var showUnlock = false
    let purchase = GamePurchase()
    let world: World?
    let directory: URL
    private let url: URL
    private var relay: AnyCancellable?

    init(directory: URL) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent("game.json")
        progress = (try? JSONDecoder().decode(GameProgress.self, from: Data(contentsOf: url))) ?? GameProgress()
        world = try? World.bundled()
        relay = purchase.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    var t: GameText { GameText(ja: progress.interfaceLanguage == "ja") }

    func save() {
        if let data = try? JSONEncoder().encode(progress) { try? data.write(to: url, options: .atomic) }
    }

    func stages(_ island: Island) -> [[(id: String, word: String)]] {
        guard let world else { return [] }
        return island.stages(world: world, language: progress.practiceLanguage)
    }

    static func day(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}

public struct KeyPalsGame: View {
    @StateObject private var store: GameStore
    @State private var pickedLanguage = false

    public init(directory: URL) { _store = StateObject(wrappedValue: GameStore(directory: directory)) }

    public var body: some View {
        ZStack {
            GameArt.cream.ignoresSafeArea()
            if store.progress.partner == nil {
                if pickedLanguage { PartnerPick(store: store) } else { LanguagePick(store: store) { pickedLanguage = true } }
            } else {
                GameTabs(store: store)
            }
        }
        .foregroundStyle(GameArt.ink)
        .task { await store.purchase.start() }
        .sheet(isPresented: $store.showUnlock) {
            UnlockSheet(purchase: store.purchase, t: store.t).presentationDetents([.medium, .large])
        }
        .onReceive(store.purchase.$unlocked) { if $0 { store.showUnlock = false } }
    }
}


struct LanguagePick: View {
    @ObservedObject var store: GameStore
    let next: () -> Void
    private let options: [(code: String, badge: String, name: String, sample: String)] = [
        ("ja", "あ", "日本語ローマ字", "さかな sakana"), ("en", "A", "English", "apple"),
        ("ko", "한", "한국어", "나비"), ("es", "ñ", "Español", "gato"),
        ("fr", "é", "Français", "soleil"), ("de", "Ä", "Deutsch", "Apfel")
    ]

    var body: some View {
        let t = store.t
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(t("ことばを えらぶ", "Pick languages")).font(.title.bold())
                    Spacer()
                    Partner.shiba.art(0).resizable().scaledToFit().frame(width: 72, height: 72)
                }
                Text(t("がめんの ことば", "App language")).font(.subheadline.bold()).foregroundStyle(GameArt.olive)
                Picker("", selection: $store.progress.interfaceLanguage) {
                    Text("日本語").tag("ja")
                    Text("English").tag("en")
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("game.uiLanguage")
                Text(t("れんしゅうする ことば", "Practice language")).font(.subheadline.bold()).foregroundStyle(GameArt.olive)
                ForEach(options, id: \.code) { o in
                    let on = store.progress.practiceLanguage == o.code
                    Button { store.progress.practiceLanguage = o.code } label: {
                        HStack(spacing: 12) {
                            Text(o.badge).font(.headline).frame(width: 34, height: 34).background(GameArt.pink, in: Circle())
                            Text(o.name).font(.headline)
                            Spacer()
                            Text(o.sample).font(.subheadline).foregroundStyle(.secondary)
                            Image(systemName: on ? "checkmark" : "chevron.right").foregroundStyle(on ? GameArt.olive : .secondary)
                        }
                        .padding(12)
                        .background(on ? GameArt.leaf : .white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? GameArt.olive : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("game.lang.\(o.code)")
                }
                BigButton(title: t("つぎへ", "Next")) { store.save(); next() }.accessibilityIdentifier("game.next")
            }
            .padding(20)
        }
    }
}

struct BigButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.title3.bold()).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(GameArt.olive, in: RoundedRectangle(cornerRadius: 16))
                .shadow(color: GameArt.olive.opacity(0.35), radius: 0, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }
}


struct PartnerPick: View {
    @ObservedObject var store: GameStore
    @State private var choice = Partner.shiba
    var body: some View {
        let t = store.t
        VStack(spacing: 18) {
            Text(t("あいぼうを えらぶ", "Choose your partner")).font(.title2.bold())
            VStack(spacing: 6) {
                Text(t("きみの あいぼう", "Your partner")).font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 4)
                    .background(GameArt.leaf, in: Capsule())
                choice.art(0).resizable().scaledToFit().frame(height: 220)
                Text(name(choice)).font(.title2.bold())
            }
            .frame(maxWidth: .infinity).padding().background(.white, in: RoundedRectangle(cornerRadius: 24))
            HStack(spacing: 10) {
                ForEach(Partner.allCases, id: \.self) { p in
                    Button { choice = p } label: {
                        VStack(spacing: 4) {
                            p.art(0).resizable().scaledToFit().frame(height: 56)
                            Text(name(p)).font(.caption.bold())
                        }
                        .padding(8).frame(maxWidth: .infinity)
                        .background(choice == p ? GameArt.leaf : .white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(choice == p ? GameArt.olive : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("game.partner.\(p.rawValue)")
                }
            }
            Text(t("いっしょに タイピングを たのしもう！", "Let's enjoy typing together!")).font(.subheadline)
            Spacer(minLength: 0)
            BigButton(title: t("この子と いっしょに がんばる", "Team up")) {
                store.progress.partner = choice.rawValue
                store.save()
            }
            .accessibilityIdentifier("game.partner.confirm")
        }
        .padding(20)
    }

    private func name(_ p: Partner) -> String {
        let t = store.t
        switch p {
        case .shiba: return t("シバ", "Shiba")
        case .cat: return t("ミケ", "Mike")
        case .panda: return t("パンダ", "Panda")
        case .rabbit: return t("うさぎ", "Bunny")
        }
    }
}


struct GameTabs: View {
    @ObservedObject var store: GameStore
    var body: some View {
        let t = store.t
        TabView {
            MapScreen(store: store).tabItem { Label(t("マップ", "Map"), systemImage: "map") }
            PartnerRoom(store: store).tabItem { Label(t("あいぼう", "Partner"), systemImage: "heart") }
            RecordScreen(store: store).tabItem { Label(t("きろく", "Record"), systemImage: "chart.bar") }
            FamilyHome(directory: store.directory).tabItem { Label(t("ワーク", "Worksheets"), systemImage: "doc.text") }
        }
        .tint(GameArt.olive)
        .onChange(of: store.progress) { _, p in
            if milestone == nil, case .streak? = p.milestone(today: Date()) { milestone = p.milestone(today: Date()) }
        }
        .sheet(item: $milestone) { m in
            MilestoneCard(store: store, milestone: m) {
                store.progress.milestonesShown = (store.progress.milestonesShown ?? []) + [m.id]
                store.save()
                milestone = nil
            }
        }
    }
    @State private var milestone: Milestone?
}

struct TopChips: View {
    @ObservedObject var store: GameStore
    var body: some View {
        let t = store.t
        let partner = Partner(rawValue: store.progress.partner ?? "") ?? .shiba
        HStack(spacing: 8) {
            chip { partner.art(store.progress.evolution).resizable().scaledToFit().frame(width: 26, height: 26) }
            chip { Text("🔥 " + t("\(store.progress.streak(today: Date()))日れんぞく", "\(store.progress.streak(today: Date()))-day streak")) }
            chip { Text("🍙 " + t("ごはん \(store.progress.food)", "Food \(store.progress.food)")) }.accessibilityIdentifier("game.food")
        }
        .font(.subheadline.bold())
    }
    private func chip<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        content().padding(.horizontal, 12).padding(.vertical, 6).background(.white, in: Capsule())
    }
}


struct MapScreen: View {
    @ObservedObject var store: GameStore
    @State private var selected: (island: Island, stage: Int)?
    @State private var playing: (island: Island, stage: Int)?

    private func title(_ i: Island) -> String {
        let t = store.t
        switch i {
        case .home: return t("ホームポジション島", "Home Row Isle")
        case .top: return t("上段の森", "Top Row Woods")
        case .bottom: return t("下段の洞窟", "Bottom Row Cave")
        case .numbers: return t("数字の山", "Number Peak")
        case .symbols: return t("記号の城", "Symbol Castle")
        case .longText: return t("長文の海", "Sentence Sea")
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                TopChips(store: store)
                Text(store.t("ぼうけんマップ", "Adventure map")).font(.title2.bold())
                ForEach(Island.allCases, id: \.self) { island in
                    islandRow(island)
                }
            }
            .padding(16)
        }
        .sheet(isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })) {
            if let s = selected {
                StageCard(store: store, island: s.island, stage: s.stage, title: title(s.island)) {
                    selected = nil
                    playing = s
                }
                .presentationDetents([.medium])
            }
        }
        .fullScreenCover(isPresented: Binding(get: { playing != nil }, set: { if !$0 { playing = nil } })) {
            if let p = playing { PracticeScreen(store: store, island: p.island, stage: p.stage) { playing = nil } }
        }
    }

    private func islandRow(_ island: Island) -> some View {
        let stages = store.stages(island)
        let previous = island.rawValue > 0 ? store.stages(Island(rawValue: island.rawValue - 1)!).count : 0
        let paid = island.rawValue >= GamePurchase.freeIslands && !store.purchase.unlocked
        let open = !paid && island.isOpen(stage: 0, progress: store.progress, stagesInPrevious: previous)
        let left = island.rawValue.isMultiple(of: 2)
        return HStack {
            if !left { Spacer() }
            VStack(spacing: 6) {
                GameArt.image("i\(island.rawValue + 1)").resizable().scaledToFit().frame(height: 120)
                    .saturation(open ? 1 : 0).opacity(open ? 1 : 0.6)
                HStack(spacing: 4) {
                    if !open { Image(systemName: paid ? "key.fill" : "lock.fill") }
                    Text(title(island)).font(.subheadline.bold())
                }
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(open ? GameArt.olive : .white, in: Capsule())
                .foregroundStyle(open ? .white : GameArt.ink)
                .onTapGesture { if paid { store.showUnlock = true } }
                .accessibilityIdentifier("game.island.\(island.rawValue)")
                ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(stages.indices, id: \.self) { i in
                        let isOpen = !paid && island.isOpen(stage: i, progress: store.progress, stagesInPrevious: previous)
                        let stars = store.progress.stars[island.stageID(i)] ?? 0
                        Button { selected = (island, i) } label: {
                            VStack(spacing: 0) {
                                Text("\(island.rawValue + 1)-\(i + 1)").font(.caption.bold())
                                Text(String(repeating: "★", count: stars) + String(repeating: "☆", count: 3 - stars)).font(.system(size: 9))
                            }
                            .padding(6).background(isOpen ? .white : Color.gray.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .disabled(!isOpen)
                        .accessibilityIdentifier("game.stage.\(island.rawValue).\(i)")
                    }
                }
                .padding(.horizontal, 2)
                }
                .frame(maxWidth: 300)
            }
            if left { Spacer() }
        }
    }
}

struct StageCard: View {
    @ObservedObject var store: GameStore
    let island: Island
    let stage: Int
    let title: String
    let start: () -> Void
    var body: some View {
        let t = store.t
        let best = store.progress.stars[island.stageID(stage)] ?? 0
        VStack(spacing: 14) {
            Text(t("ステージ", "Stage") + " \(island.rawValue + 1)-\(stage + 1)").font(.caption.bold())
                .padding(.horizontal, 12).padding(.vertical, 4).background(GameArt.leaf, in: Capsule())
            Text(title).font(.title2.bold())
            VStack(alignment: .leading, spacing: 10) {
                row(1, t("さいごまで 打つ", "Finish the stage"))
                row(2, t("せいかくりつ 90% 以上", "90% accuracy or better"))
                row(3, t("1分に 40もじ 以上", "40 keys per minute"))
            }
            .padding().background(.white, in: RoundedRectangle(cornerRadius: 16))
            Text(t("さいこう", "Best") + " " + String(repeating: "★", count: best) + String(repeating: "☆", count: 3 - best))
            BigButton(title: t("はじめる", "Start"), action: start).accessibilityIdentifier("game.start")
        }
        .padding(20)
    }
    private func row(_ n: Int, _ text: String) -> some View {
        HStack {
            Text(String(repeating: "★", count: n) + String(repeating: "☆", count: 3 - n)).foregroundStyle(GameArt.olive)
            Text(text)
            Spacer()
        }
    }
}


struct PracticeScreen: View {
    @ObservedObject var store: GameStore
    @Environment(\.requestReview) private var requestReview
    let island: Island
    let stage: Int
    let close: () -> Void
    @State private var index = 0
    @State private var typed = ""
    @State private var stepsDone = 0
    @State private var hop = false
    @State private var combo = 0
    @State private var hits = 0
    @State private var misses = 0
    @State private var started = Date()
    @State private var result: (stars: Int, food: Int)?
    @State private var shake = false
    @FocusState private var focused: Bool

    private var words: [(id: String, word: String)] {
        let all = store.stages(island)
        return stage < all.count ? all[stage] : []
    }
    private var lang: String { store.progress.practiceLanguage }
    private var target: TypingTarget? {
        guard index < words.count else { return nil }
        return TypingTarget(word: words[index].word, language: lang, raw: words[index].id.hasPrefix("drill."))
    }

    var body: some View {
        ZStack {
            (result == nil ? GameArt.cream : GameArt.pink).ignoresSafeArea()
            if let result { clear(result) } else { practice }
        }
        .foregroundStyle(GameArt.ink)
    }

    private var practice: some View {
        let t = store.t
        let partner = Partner(rawValue: store.progress.partner ?? "") ?? .shiba
        return VStack(spacing: 14) {
            HStack {
                Button(action: close) { Image(systemName: "xmark").font(.headline).padding(10).background(.white, in: Circle()) }
                    .accessibilityIdentifier("game.close")
                Text(t("れんしゅう中", "Practicing")).font(.headline)
                Spacer()
                Text("\(min(index + 1, words.count)) / \(words.count)").font(.subheadline.bold())
                    .padding(.horizontal, 10).padding(.vertical, 4).background(GameArt.leaf, in: Capsule())
            }
            ProgressView(value: Double(index), total: Double(max(1, words.count))).tint(GameArt.olive)
            GeometryReader { geo in
                let total = max(1, words.reduce(0) { $0 + TypingTarget(word: $1.word, language: lang, raw: $1.id.hasPrefix("drill.")).canonicalKeys.count })
                let walked: CGFloat = min(1, CGFloat(stepsDone) / CGFloat(total))
                let span: CGFloat = max(0, geo.size.width - 140)
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 18).fill(GameArt.leaf.opacity(0.5))
                    GameArt.image("i\(island.rawValue + 1)").resizable().scaledToFit().frame(height: 64)
                        .position(x: geo.size.width - 44, y: geo.size.height / 2)
                    partner.art(store.progress.evolution).resizable().scaledToFit().frame(height: 64 * Partner.scale(store.progress.evolution))
                        .rotationEffect(.degrees(shake ? -10 : 0))
                        .offset(x: 8 + walked * span, y: hop ? -18 : -6)
                    if combo >= 3 {
                        Text(t("\(combo) コンボ！", "\(combo) combo!")).font(.title3.bold())
                            .padding(.horizontal, 14).padding(.vertical, 6).background(GameArt.pink, in: Capsule())
                            .position(x: geo.size.width / 2, y: 20)
                            .accessibilityIdentifier("game.combo")
                    }
                }
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: stepsDone)
                .animation(.spring(response: 0.2, dampingFraction: 0.4), value: hop)
            }
            .frame(height: 84)
            if let target {
                VStack(spacing: 10) {
                    Text(target.word).font(.system(size: 44, weight: .heavy, design: .rounded)).minimumScaleFactor(0.4).lineLimit(1)
                        .accessibilityIdentifier("game.word")
                    keysLine(target)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 24)
                .background(.white, in: RoundedRectangle(cornerRadius: 24))
                hint(target)
                Spacer(minLength: 0)
                GameKeyboard(layout: target.layout, next: nextKey(target), word: target.canonicalKeys) { press($0) }
            }
        }
        .padding(16)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { key in
            guard let c = key.characters.first, let mapped = hardwareKey(c) else { return .ignored }
            press(mapped)
            return .handled
        }
        .onAppear { started = Date(); focused = true }
    }

    private func hardwareKey(_ c: Character) -> Character? {
        guard let layout = target?.layout else { return nil }
        if c == " " || layout.position(of: c) != nil { return c }
        let base = Character(c.lowercased())
        for (r, row) in FingerKeyboard.rows.enumerated() {
            if let col = Array(row).firstIndex(of: base), r < layout.rows.count, col < layout.rows[r].count {
                let key = Array(layout.rows[r])[col]
                return c.isUppercase ? layout.shifted(key) ?? key : key
            }
        }
        return c.isLetter || c.isNumber || c.isPunctuation ? c : nil
    }

    private func keysLine(_ target: TypingTarget) -> some View {
        let keys = target.canonicalKeys
        let done = typedKeys().count
        return HStack(spacing: 1) {
            ForEach(Array(keys.enumerated()), id: \.offset) { i, k in
                Text(String(k)).font(.system(size: 26, weight: .bold, design: .monospaced))
                    .foregroundStyle(i < done ? GameArt.olive : (i == done ? GameArt.ink : .secondary))
                    .padding(.horizontal, 2)
                    .background(i == done ? GameArt.pink : .clear, in: RoundedRectangle(cornerRadius: 4))
            }
        }
    }

    private func typedKeys() -> [Character] { Array(typed) }

    private func nextKey(_ target: TypingTarget) -> Character? {
        if case .next(let k) = target.step(typed) { return k }
        return nil
    }

    private func hint(_ target: TypingTarget) -> some View {
        let t = store.t
        let key = nextKey(target)
        let finger = key.flatMap { target.layout.finger($0) }
        let left = key.flatMap { target.layout.isLeftHand($0) } ?? true
        let hand = left ? t("ひだりの", "Left ") : t("みぎの", "Right ")
        let name: String
        switch finger {
        case .little: name = t("こゆび", "little finger")
        case .ring: name = t("くすりゆび", "ring finger")
        case .middle: name = t("なかゆび", "middle finger")
        case .index: name = t("ひとさしゆび", "index finger")
        default: name = ""
        }
        let shift = key.map { target.layout.needsShift($0) } == true ? t(" + Shift", " + Shift") : ""
        return Text(key.map { hand + name + t("で ", ": ") + String($0).uppercased() + shift } ?? "")
            .font(.headline)
    }

    private func press(_ c: Character) {
        guard let target else { return }
        let attempt = typed + String(c)
        switch target.step(attempt) {
        case .wrong: miss(c)
        case .next: typed = attempt; hit(c)
        case .complete: typed = attempt; hit(c); advance()
        }
    }

    private func hit(_ key: Character?) {
        hits += 1
        stepsDone += 1
        combo += 1
        if let key { store.progress.record(key: key, correct: true) }
    }

    private func miss(_ key: Character?) {
        misses += 1
        combo = 0
        if let key { store.progress.record(key: key, correct: false) }
        withAnimation(.easeInOut(duration: 0.08).repeatCount(3)) { shake.toggle() }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func advance() {
        typed = ""
        hop = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { hop = false }
        index += 1
        if index >= words.count {
            let seconds = max(1, Int(Date().timeIntervalSince(started)))
            result = store.progress.finish(stage: island.stageID(stage), cards: words.map { $0.id }.filter { !$0.hasPrefix("drill.") && !$0.hasPrefix("home.") && !$0.hasPrefix("phrase.") },
                                           typed: hits, misses: misses, seconds: seconds, day: GameStore.day())
            if store.progress.clearedStages >= 3, store.progress.reviewAsked != true,
               !ProcessInfo.processInfo.arguments.contains("-ui-testing") {
                store.progress.reviewAsked = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { requestReview() }
            }
            store.save()
        }
    }

    private func clear(_ r: (stars: Int, food: Int)) -> some View {
        let t = store.t
        let partner = Partner(rawValue: store.progress.partner ?? "") ?? .shiba
        return VStack(spacing: 18) {
            Text(t("ステージ", "Stage") + " \(island.rawValue + 1)-\(stage + 1)").font(.caption.bold())
                .padding(.horizontal, 12).padding(.vertical, 4).background(.white, in: Capsule())
            Text(t("ステージクリア", "Stage clear")).font(.largeTitle.bold()).accessibilityIdentifier("game.clear")
            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: i < r.stars ? "star.fill" : "star").font(.system(size: i == 1 ? 54 : 40))
                        .foregroundStyle(GameArt.olive)
                }
            }
            partner.art(store.progress.evolution).resizable().scaledToFit().frame(height: 220 * Partner.scale(store.progress.evolution))
            Text("+\(r.food) " + t("ごはん", "food")).font(.title.bold())
                .padding(.horizontal, 24).padding(.vertical, 12).background(.white, in: RoundedRectangle(cornerRadius: 20))
            Text(t("せいかくりつ", "Accuracy") + " \(hits * 100 / max(1, hits + misses))%").font(.headline)
            BigButton(title: t("マップへ", "Back to map"), action: close).accessibilityIdentifier("game.done")
        }
        .padding(20)
    }
}

struct GameKeyboard: View {
    let layout: KeyboardLayout
    let next: Character?
    var word: [Character] = []
    var onKey: (Character) -> Void = { _ in }
    @State private var shift = false

    private var needsShift: Bool { word.contains { layout.needsShift($0) } }

    var body: some View {
        let target = next.flatMap { layout.position(of: $0) }
        let shiftNext = next.map { layout.needsShift($0) } ?? false
        VStack(spacing: 5) {
            if word.contains(where: \.isNumber) {
                row(Array("1234567890"), r: -1, target: nil, nextChar: next)
            }
            let extra = Array("-,.;:!?'").filter { c in word.contains(c) && layout.position(of: c) == nil }
            if !extra.isEmpty {
                row(extra, r: -1, target: nil, nextChar: next)
            }
            ForEach(Array(layout.rows.enumerated()), id: \.offset) { r, letters in
                HStack(spacing: 3) {
                    if r == 2 && needsShift {
                        Button { shift.toggle() } label: {
                            Image(systemName: shift ? "shift.fill" : "shift").font(.system(size: 15, weight: .bold))
                                .frame(width: 34, height: 40)
                                .background((shiftNext ? GameArt.pink : Color.white), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(shiftNext ? GameArt.ink : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("key.shift")
                    }
                    row(Array(letters), r: r, target: target, nextChar: next)
                }
                .padding(.leading, CGFloat(max(0, r)) * 10)
            }
            if word.contains(" ") {
                key(" ", label: "space", on: next == " ", tint: .white, width: nil)
                    .padding(.horizontal, 60)
            }
        }
    }

    private func row(_ letters: [Character], r: Int, target: (row: Int, column: Int)?, nextChar: Character?) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(letters.enumerated()), id: \.offset) { c, base in
                let typed = shift ? (layout.shifted(base) ?? base) : base
                let on = r >= 0 ? (target?.row == r && target?.column == c) : nextChar == base
                key(typed, label: String(typed).uppercased(), on: on, tint: GameArt.finger(layout.finger(base)), width: nil)
            }
        }
    }

    private func key(_ c: Character, label: String, on: Bool, tint: Color, width: CGFloat?) -> some View {
        Button {
            onKey(c)
            shift = false
        } label: {
            Text(label).font(.system(size: 16, weight: .bold, design: .rounded))
                .frame(maxWidth: width ?? .infinity, minHeight: 40)
                .background(tint.opacity(on ? 1 : 0.55), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(on ? GameArt.ink : .clear, lineWidth: 2))
                .offset(y: on ? -3 : 0)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("key.\(c == " " ? "space" : String(c))")
    }
}


struct PartnerRoom: View {
    @ObservedObject var store: GameStore
    @State private var evolved: Int?
    var body: some View {
        let t = store.t
        let partner = Partner(rawValue: store.progress.partner ?? "") ?? .shiba
        let p = store.progress
        VStack(spacing: 16) {
            TopChips(store: store)
            partner.art(p.evolution).resizable().scaledToFit().frame(height: 240 * Partner.scale(p.evolution))
                .padding().frame(maxWidth: .infinity).background(GameArt.pink, in: RoundedRectangle(cornerRadius: 24))
            if let need = p.foodToNextEvolution {
                Text(t("しんかまで あと \(need) ごはん", "\(need) food to evolve")).font(.headline).accessibilityIdentifier("game.toEvolve")
            } else {
                Text(t("さいごの すがた！", "Final form!")).font(.headline)
            }
            BigButton(title: t("ごはんを あげる", "Feed")) {
                let before = store.progress.evolution
                let amount = min(store.progress.food, store.progress.foodToNextEvolution ?? store.progress.food)
                if store.progress.feed(amount) {
                    store.save()
                    if store.progress.evolution > before { evolved = store.progress.evolution }
                }
            }
            .disabled(p.food == 0)
            .opacity(p.food == 0 ? 0.5 : 1)
            .accessibilityIdentifier("game.feed")
            Spacer(minLength: 0)
        }
        .padding(16)
        .sheet(isPresented: Binding(get: { evolved != nil }, set: { if !$0 { evolved = nil } })) {
            if let e = evolved {
                VStack(spacing: 18) {
                    Text(t("しんか！", "Evolution!")).font(.largeTitle.bold())
                    HStack {
                        partner.art(e - 1).resizable().scaledToFit().frame(height: 130)
                        Image(systemName: "arrow.right").font(.title)
                        partner.art(e).resizable().scaledToFit().frame(height: 170)
                    }
                    ShareLink(item: t("相棒が しんかしたよ", "My keyboard pal evolved") + " #KeyPals "
                              + t("#タイピング練習", "#TouchTyping") + " " + MilestoneCard.storeURL) {
                        Label(t("シェアする", "Share"), systemImage: "square.and.arrow.up").font(.headline)
                    }
                    BigButton(title: t("やったね！", "Yay!")) {
                        store.progress.milestonesShown = (store.progress.milestonesShown ?? []) + ["evo\(e)"]
                        store.save()
                        evolved = nil
                    }
                }
                .padding(24)
                .presentationDetents([.medium])
            }
        }
    }
}


struct MilestoneCard: View {
    @ObservedObject var store: GameStore
    let milestone: Milestone
    let done: () -> Void

    static let storeURL = "https://apps.apple.com/app/id6850640135"

    var body: some View {
        let t = store.t
        let partner = Partner(rawValue: store.progress.partner ?? "") ?? .shiba
        let title: String
        let line: String
        switch milestone {
        case .evolved(let n):
            title = t("しんか！", "Evolution!")
            line = t("相棒が \(n + 1) だんかいめに しんかしたよ", "My partner reached form \(n + 1)")
        case .streak(let n):
            title = t("\(n)日れんぞく！", "\(n)-day streak!")
            line = t("\(n)日つづけて タイピングしたよ", "I practiced typing \(n) days in a row")
        }
        let share = line + " #KeyPals " + t("#タイピング練習", "#TouchTyping") + " " + Self.storeURL
        return VStack(spacing: 18) {
            Text(title).font(.largeTitle.bold()).accessibilityIdentifier("game.milestone")
            partner.art(store.progress.evolution).resizable().scaledToFit().frame(height: 180 * Partner.scale(store.progress.evolution))
            Text(line).font(.headline).multilineTextAlignment(.center)
            ShareLink(item: share) {
                Label(t("シェアする", "Share"), systemImage: "square.and.arrow.up").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(GameArt.leaf, in: RoundedRectangle(cornerRadius: 14))
            }
            .accessibilityIdentifier("game.milestone.share")
            BigButton(title: t("やったね！", "Yay!"), action: done)
        }
        .padding(24)
        .presentationDetents([.medium, .large])
    }
}


struct RecordScreen: View {
    @ObservedObject var store: GameStore
    var body: some View {
        let t = store.t
        let layout = KeyboardLayout.forLanguage(store.progress.practiceLanguage)
        let week = (0..<7).reversed().map { offset -> (String, Int) in
            let day = GameStore.day(Calendar.current.date(byAdding: .day, value: -offset, to: Date()) ?? Date())
            return (String(day.suffix(2)), store.progress.practiceSeconds[day] ?? 0)
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(t("ゆびの ヒートマップ", "Finger heat map")).font(.title2.bold())
                if !store.purchase.unlocked {
                    Button { store.showUnlock = true } label: {
                        Label(t("ヒートマップは ぜんぶの 島と いっしょに ひらきます", "The heat map unlocks with every island"), systemImage: "key.fill")
                            .font(.subheadline.bold()).padding(12).frame(maxWidth: .infinity)
                            .background(GameArt.leaf, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("game.heat.unlock")
                }
                VStack(spacing: 4) {
                    ForEach(Array(layout.rows.enumerated()), id: \.offset) { r, row in
                        HStack(spacing: 3) {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, key in
                                let s = store.progress.keyStats[String(key)]
                                let acc = s?.accuracy ?? 0
                                Text(String(key).uppercased()).font(.caption.bold())
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background((s == nil ? Color.gray.opacity(0.15) : Color(red: 1 - acc, green: 0.4 + 0.5 * acc, blue: 0.3)),
                                                in: RoundedRectangle(cornerRadius: 6))
                            }
                        }
                        .padding(.leading, CGFloat(r) * 10)
                    }
                }
                .blur(radius: store.purchase.unlocked ? 0 : 6)
                .allowsHitTesting(store.purchase.unlocked)
                Text(t("この 1しゅうかん", "This week")).font(.title3.bold())
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(week.indices, id: \.self) { i in
                        let (day, seconds) = week[i]
                        VStack {
                            RoundedRectangle(cornerRadius: 4).fill(GameArt.olive)
                                .frame(height: max(4, CGFloat(min(seconds, 1800)) / 1800 * 120))
                            Text(day).font(.caption2)
                        }
                    }
                }
                .frame(height: 150)
                HStack(spacing: 20) {
                    Link(t("いけん・おといあわせ", "Feedback"), destination: URL(string: "mailto:2522855586@qq.com?subject=KeyPals")!)
                    Link(t("ヘルプ・プライバシー", "Help & privacy"), destination: URL(string: "https://hgsldswk-alt.github.io/kidstyping-support/")!)
                }
                .font(.footnote)
                .padding(.top, 12)
            }
            .padding(16)
        }
    }
}
