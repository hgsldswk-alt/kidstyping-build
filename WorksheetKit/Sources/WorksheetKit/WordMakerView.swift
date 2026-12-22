#if os(iOS)
import SwiftUI
import PhotosUI
import UIKit

private struct PuzzleFace: View {
    let card: WordRiddle
    var body: some View {
        VStack(spacing: 14) {
            Text(PracticeCard.appName).font(.headline).foregroundStyle(Color.brown)
            Text(verbatim: "\(card.scene.icon)   \(card.word.picture)   \(card.scene.icon)")
                .font(.system(size: 48)).lineLimit(1).minimumScaleFactor(0.52)
                .accessibilityHidden(true)
            Text(card.blanks).font(.system(size: 38, weight: .black, design: .rounded))
            Text(card.word.clue).font(.title3.bold()).multilineTextAlignment(.center)
            Text(card.rule).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
        }
        .foregroundStyle(Color(red: 0.27, green: 0.06, blue: 0.03))
        .padding(21).frame(maxWidth: .infinity)
        .background(card.scene == .moon ? Color(red: 0.89, green: 0.91, blue: 1) :
                        card.scene == .beach ? Color(red: 1, green: 0.93, blue: 0.7) :
                        Color(red: 0.87, green: 0.94, blue: 0.76), in: RoundedRectangle(cornerRadius: 25))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text([PracticeCard.appName, card.blanks, card.word.clue, card.rule].joined(separator: ". ")))
        .accessibilityIdentifier("worksheet.makerFace")
    }
}

struct WordMakerView: View {
    let library: WorksheetLibrary
    let child: UUID
    @State var japanese: Bool
    private enum Page { case home, example, play, won, editor, preview, parent, share, receiveGate, receive, confirm }
    @State private var page = Page.home
    @State private var bank: WordBank?
    @State private var book: WordBook?
    @State private var card: WordRiddle?
    @State private var draft: WordRiddle?
    @State private var typed = ""
    @State private var raw = ""
    @State private var error = ""
    @State private var notice = ""
    @State private var photo: PhotosPickerItem?
    @State private var png: Data?
    @State private var worldOpen = false
    @State private var hintLevel = 0
    @State private var systemKeyboard = false
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var phase
    private var today: PracticeDay { PracticeDay(Date(), calendar: .current) }
    private func tr(_ ja: String, _ en: String) -> String { locale.language.languageCode?.identifier == "ja" ? ja : en }
    private func action(_ text: String, _ id: String, _ body: @escaping () -> Void) -> some View {
        Button(action: body) {
            Text(text).font(.headline).frame(maxWidth: .infinity, minHeight: 42)
        }.buttonStyle(.borderedProminent).accessibilityIdentifier("worksheet." + id)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 17) {
                if !error.isEmpty { Text(error).foregroundStyle(Color.red).accessibilityIdentifier("worksheet.makerError") }
                if let book, let bank {
                    switch page {
                    case .home: selection(bank, book)
                    case .example: if let card { example(card) }
                    case .play: if let card { play(card) }
                    case .won: if let card { success(card, book) }
                    case .editor: if let draft, let card { editor(draft, excluding: card) }
                    case .preview, .share: if let draft { preview(draft) }
                    case .parent: WorksheetParentCheck { if phase == .active { page = .share } }
                    case .receiveGate: WorksheetParentCheck { if phase == .active { page = .receive } }
                    case .receive: receive(bank)
                    case .confirm:
                        if let draft {
                            PuzzleFace(card: draft)
                            Text(tr("いまの きろくは そのままです。", "Existing progress stays on this device."))
                            action(tr("無料で あそぶ", "Play for free"), "makerOpen") { start(draft) }
                        }
                    }
                } else { action(tr("よみなおす", "Reload"), "makerRetry") { reload() } }
            }.padding(18).frame(maxWidth: 620).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(red: 1, green: 0.968, blue: 0.932).ignoresSafeArea())
        .navigationTitle(tr("もんだいを つくろう", "Little Quiz Maker"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if page != .home {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("やめる", "Cancel")) { clear(); reload() }.accessibilityIdentifier("worksheet.makerCancel")
                }
            }
        }
        .sheet(isPresented: $worldOpen, onDismiss: { reload() }) {
            WorldLesson(library: library, child: child)
        }
        .onAppear { if bank == nil { reload() } }
        .onChange(of: phase) { _, state in
            if state == .background { clear() }
            if state == .active && page == .home { reload() }
        }
    }

    private func selection(_ bank: WordBank, _ book: WordBook) -> some View {
        let groups = bank.courses(japanese)
        let next = book.next(in: groups, day: today)
        let fresh = groups.filter { book.started[$0.id] == nil && book.records[$0.lesson.id]?.solved == nil }.count
        let total = groups.map { $0.items.count }.reduce(0,+)
        let independent = groups.filter { book.records[$0.test.id]?.independent == true }.count
        let covered = groups.filter { book.records[$0.test.id]?.solved != nil }.count
        return VStack(spacing: 15) {
            action("探索小百科 · World · 5 languages", "makerWorld") { worldOpen = true }
            Picker(tr("ことば", "Course"), selection: $japanese) {
                Text("English").tag(false)
                Text("日本語").tag(true)
            }.pickerStyle(.segmented).accessibilityIdentifier("worksheet.makerLanguage")
            Text("🐱   →   🎩").font(.system(size: 42)).accessibilityHidden(true).opacity(japanese ? 0 : 1)
                .overlay { if japanese { Text("☂️   →   🦀").font(.system(size: 42)).accessibilityHidden(true) } }
            if let next {
                let review = next.reserved || book.retries[next.id] != nil
                action(next.reserved ? tr("はじめての えに ちょうせん", "Try a new picture") :
                        review ? tr("もういちど", "Review a tricky word") : tr("きょうの おだい", "Play today’s puzzle"), "makerToday") {
                    if review { start(next) } else { begin(next.group) }
                }
            } else { Text(tr("ぜんぶ ためしたよ。すきな おだいを もういちど！", "All themes tried. Pick a favourite to play again.")) }
            Text(tr("ことば \(total) ・ のこり \(fresh) グループ", "\(total) words · \(fresh) new themes left"))
                .font(.headline).accessibilityIdentifier("worksheet.makerCount")
            Text(tr("べつの ひに ひとりで できた \(independent) / \(covered)",
                    "Later-day puzzles solved independently \(independent) / \(covered)")).font(.footnote)
            action(tr("保護者の方へ · 問題を受け取る", "Grown-ups · Receive a puzzle"), "makerReceive") { page = .receiveGate }
            ForEach(groups) { group in
                Button { begin(group) } label: {
                    HStack {
                        Text(group.japanese ? "\(group.part) ＿" : "_ \(group.part)")
                            .font(.headline.monospaced())
                        Spacer()
                        Text(group.examples.map { $0.word.picture }.joined(separator: "  "))
                        if book.records[group.lesson.id]?.solved != nil { Image(systemName: "checkmark.circle.fill") }
                        Image(systemName: "chevron.right")
                    }.padding(16).background(.white, in: RoundedRectangle(cornerRadius: 15))
                }.accessibilityIdentifier("worksheet.theme." + group.id)
            }
            Text("KidsTyping · v\(bank.version)").font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func example(_ item: WordRiddle) -> some View {
        let group = item.group
        Text(group.japanese ? "「\(group.part)」の あとを かえよう" : "Keep “\(group.part)”. Change the start!")
            .font(.title2.bold()).multilineTextAlignment(.center)
        HStack(spacing: 8) {
            ForEach(group.examples, id: \.id) { sample in
                if sample.index == 1 { Image(systemName: "arrow.right") }
                VStack(spacing: 10) {
                    Text(sample.word.picture).font(.system(size: 58))
                    if group.japanese { Text(sample.word.word).font(.title2.bold()) }
                    Text(sample.word.keys).font(.title.monospaced().bold())
                }.padding(.vertical, 24).frame(maxWidth: .infinity)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18))
            }
        }
        if group.id == "en-at" { Text("🐱 + 🎩").font(.largeTitle) }
        action(tr("やってみよう", "My turn"), "makerTry") { start(item) }
    }

    @ViewBuilder private func play(_ current: WordRiddle) -> some View {
        let guide = hintLevel > 1 ? current.guide(typed) : nil
        PuzzleFace(card: current)
        if let guide {
            switch guide {
            case .key(let key), .system(let key): Text(tr("つぎは ", "Next key ") + String(key).uppercased()).font(.title3.bold())
            case .erase: Text(tr("ひとつ けそう", "Erase the last key"))
            case .ready: Text(tr("こたえを かくにん", "Ready to check"))
            }
        }
        if !notice.isEmpty { Text(notice).font(.headline).accessibilityIdentifier("worksheet.makerNudge") }
        if systemKeyboard {
            TextField(tr("こたえ", "Your answer"), text: $typed)
                .autocorrectionDisabled().textInputAutocapitalization(.never).textFieldStyle(.roundedBorder)
                .onSubmit { submit(current) }.accessibilityIdentifier("worksheet.makerInput")
        } else {
            Text(typed.isEmpty ? "…" : typed).font(.title2.bold().monospaced())
            FingerKeyboardView(answer: $typed, requestedHint: guide)
        }
        Button(tr("キーボードを かえる", "Switch keyboard")) { systemKeyboard.toggle() }.accessibilityIdentifier("worksheet.makerKeyboard")
        action(tr("こたえる", "Check"), "makerCheck") { submit(current) }.disabled(typed.cleaned.isEmpty)
        Button(tr("ヒント", "Hint")) {
            if change({ try $0.askForHelp(current, day: today) }) {
                hintLevel = min(2, hintLevel + 1)
                notice = hintLevel == 1 ? current.nudge : ""
            }
        }.accessibilityIdentifier("worksheet.makerHint")
    }

    @ViewBuilder private func success(_ current: WordRiddle, _ book: WordBook) -> some View {
        Text("✨  " + current.word.picture + "  ✨").font(.system(size: 52))
        Text(current.word.keys).font(.largeTitle.monospaced().bold())
        Text(tr("できたね！", "You got it!")).font(.title2.bold()).accessibilityIdentifier("worksheet.makerWin")
        if current.reserved {
            Text(book.records[current.id]?.independent == true ? tr("ヒントなしで できたね", "First try, no help!") :
                 tr("いっしょに できたね", "Solved with practice"))
        } else if current.index == 2 && book.records[current.group.test.id]?.solved == nil {
            Text(tr("あしたは あたらしい えだよ", "Come back tomorrow for a new picture."))
        }
        action(tr("べつの もんだいを つくる", "Make a different puzzle"), "makerCreate") {
            guard let index = current.alternatives.last else { return }
            draft = WordRiddle(group: current.group, index: index, scene: current.scene)
            page = .editor
        }
        Button(tr("もどる", "Back to themes")) { clear(); reload() }
    }

    @ViewBuilder private func editor(_ edited: WordRiddle, excluding previous: WordRiddle) -> some View {
        PuzzleFace(card: edited)
        Text(tr("えを えらぼう", "Pick a picture")).font(.headline)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72))]) {
            ForEach(previous.alternatives, id: \.self) { i in
                Button { draft = WordRiddle(group: edited.group, index: i, hideAll: edited.hideAll, scene: edited.scene) } label: {
                    Text(edited.group.items[i].picture).font(.title).frame(maxWidth: .infinity, minHeight: 54)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay { if edited.index == i { RoundedRectangle(cornerRadius: 14).strokeBorder(lineWidth: 3) } }
                }.accessibilityLabel(Text(edited.group.items[i].clue)).accessibilityIdentifier("worksheet.option.\(i)")
            }
        }
        Picker(tr("かくす", "Hide"), selection: Binding(get: { edited.hideAll }, set: { draft?.hideAll = $0 })) {
            Text(tr("かわるところ", "Changing part")).tag(false)
            Text(tr("ぜんぶ", "Whole word")).tag(true)
        }.pickerStyle(.segmented).accessibilityIdentifier("worksheet.makerMask")
        Picker(tr("ばしょ", "Scene"), selection: Binding(get: { edited.scene }, set: { draft?.scene = $0 })) {
            ForEach(WordScene.allCases, id: \.self) { s in Text(s.icon).tag(s) }
        }.pickerStyle(.segmented).accessibilityIdentifier("worksheet.makerScene")
        action(tr("カードを みる", "Preview card"), "makerPreview") { png = nil; page = .preview }
    }

    @ViewBuilder private func preview(_ item: WordRiddle) -> some View {
        if let token = item.code, let message = item.message {
            Text(tr("とどくカード", "What they’ll receive")).font(.title2.bold())
            if let png, let bitmap = UIImage(data: png) {
                Image(uiImage: bitmap).resizable().scaledToFit().frame(maxWidth: 360)
                    .accessibilityLabel(Text(item.publicLines.joined(separator: ". ")))
                    .accessibilityIdentifier("worksheet.makerPNG")
            } else { PuzzleFace(card: item) }
            Text(message).font(.caption).accessibilityIdentifier("worksheet.makerText")
                .task(id: token) { png = Self.makePNG(item) }
            if page == .preview {
                action(tr("おうちの方に みせる", "Ask a grown-up"), "makerAsk") { page = .parent }
                Button(tr("なおす", "Edit")) { png = nil; page = .editor }
            } else if page == .share {
                Text(tr("名前や成績を含みません。", "No names, answers or scores.")).font(.callout)
                if let png, let image = UIImage(data: png) {
                    ShareLink(item: CardPNG(data: png), preview: SharePreview("KidsTyping", image: Image(uiImage: image))) {
                        Label(tr("画像を共有", "Share picture"), systemImage: "photo")
                    }.accessibilityIdentifier("worksheet.makerSharePNG")
                }
                ShareLink(item: message) { Label(tr("問題を共有", "Share puzzle"), systemImage: "square.and.arrow.up") }
                    .accessibilityIdentifier("worksheet.makerShareText")
            }
        }
    }

    @MainActor static func makePNG(_ item: WordRiddle) -> Data? {
        guard let token = item.code, let qr = PracticeCardImage.render(code: token) else { return nil }
        let content = VStack(spacing: 12) {
            PuzzleFace(card: item)
            Image(decorative: qr, scale: 1).interpolation(.none).resizable()
                .frame(width: CGFloat(qr.width) / 3, height: CGFloat(qr.height) / 3)
            Text(token).font(.system(size: 14, weight: .medium, design: .monospaced))
        }
        .frame(width: 350).padding(22).background(.white)
        .environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .medium)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        guard let bytes = renderer.uiImage?.pngData(),
              (try? PracticeCardImage.payload(bytes)) == token else { return nil }
        return bytes
    }

    @ViewBuilder private func receive(_ bank: WordBank) -> some View {
        Text(tr("KM1 で はじまる もんだい", "Open a KM1 puzzle")).font(.title2.bold())
        PhotosPicker(selection: $photo, matching: .images) {
            Label(tr("写真から読み込む", "Choose a card from Photos"), systemImage: "photo")
        }.task(id: photo) {
            guard let selected = photo else { return }
            defer { photo = nil }
            do {
                guard let data = try await selected.loadTransferable(type: Data.self) else { throw WorksheetProblem.invalidSave }
                let token = try await Task.detached { try PracticeCardImage.payload(data) }.value
                guard !Task.isCancelled, selected == photo, page == .receive, phase != .background else { return }
                accept(token, bank)
            } catch { if !Task.isCancelled { invalid() } }
        }
        TextField("KM1:", text: $raw, axis: .vertical)
            .lineLimit(2...6).autocorrectionDisabled().textInputAutocapitalization(.never)
            .textFieldStyle(.roundedBorder).accessibilityIdentifier("worksheet.makerCode")
        action(tr("確認", "Preview puzzle"), "makerRead") { accept(raw, bank) }
    }

    private func accept(_ text: String, _ bank: WordBank) {
        guard let parsed = bank.receive(text) else { invalid(); return }
        draft = parsed; error = ""; raw = ""; page = .confirm
    }
    private func invalid() {
        error = tr("よみこめません。問題とバージョンを確認してください。", "Check the card and your word pack version.")
    }
    private func submit(_ item: WordRiddle) {
        guard page == .play, !typed.cleaned.isEmpty else { return }
        var ok = false
        guard change({ ok = try $0.check(typed, on: item, day: today) }) else { return }
        if ok {
            typed = ""; page = .won; notice = ""
        } else {
            notice = item.group.japanese ? "さいごの かなを みなおそう。" : "Check the letters you changed."
            if item.hideAll { notice = tr("えと もじの かずを みよう。", "Look at the picture and count the blanks.") }
            hintLevel = max(1, hintLevel)
        }
    }
    private func start(_ item: WordRiddle) {
        hintLevel = 0; card = item; typed = ""; notice = ""; error = ""; page = .play
    }
    private func begin(_ group: WordBank.Group) {
        if change({ $0.demonstrate(group, day: today) }) {
            card = group.lesson; page = .example
        }
    }
    private func change(_ action: (inout WordBook) throws -> Void) -> Bool {
        guard let prior = book else { return false }
        do {
            var next = prior
            try action(&next)
            try library.saveGame(next, replacing: prior)
            book = next; error = ""; return true
        } catch { invalid(); return false }
    }
    private func clear() {
        page = .home; raw = ""; typed = ""; draft = nil; card = nil; photo = nil
        error = ""; notice = ""; png = nil
    }
    private func reload() {
        do { bank = try WordBank.current(); book = try library.game(for: child); error = "" }
        catch { book = nil; self.error = tr("きろくを 開けません。", "Cannot open the word pack or saved game.") }
    }
}
#endif
