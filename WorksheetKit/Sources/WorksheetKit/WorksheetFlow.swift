#if os(iOS)
import SwiftUI
import Foundation

public struct WorksheetFlow: View {
    private enum Page { case home, gate, prepare, review, practice }
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var phase
    @State private var page: Page = .home
    @State private var deck: WorksheetSession?
    @State private var draft = WorksheetDraft(kind: .reading)
    @State private var kind: StudyKind = .reading
    @State private var paste = ""
    @State private var typed = ""
    @State private var colorKeys = false
    @State private var feedback = ""
    @State private var error = ""
    @State private var unreadable = false
    @State private var replacing = false
    @State private var returnToReview = false
    @State private var started = false
    @State private var showWeek = false
    @State private var promptBegan: ContinuousClock.Instant?
    private struct Owner {
        let library: WorksheetLibrary
        let child: UUID
        let list: UUID
        let newList: Bool
        let lesson: StarterLesson?
    }
    private let owner: Owner?
    @FocusState private var focused: Bool
    private let file: URL
    private let green = Color(red: 83/255.0, green: 116/255.0, blue: 0)
    private let ink = Color(red: 68/255.0, green: 8/255.0, blue: 0)

    public init(saveURL: URL) {
        file = saveURL
        owner = nil
    }

    init(library: WorksheetLibrary, child: UUID, list: UUID, newList: Bool, lesson: StarterLesson? = nil) {
        file = library.documentURL(child: child, list: list)
        owner = Owner(library: library, child: child, list: list, newList: newList, lesson: lesson)
    }

    private func tr(_ ja: String, _ en: String) -> String {
        locale.language.languageCode?.identifier == "ja" ? ja : en
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if page != .home {
                        Button { home() } label: {
                            Image(systemName: "xmark").bold().frame(width: 44, height: 44)
                        }.accessibilityLabel(Text(tr("閉じる","Close")))
                    }
                }
                if !error.isEmpty {
                    Text(error).font(.callout.bold()).foregroundStyle(.red).accessibilityIdentifier("worksheet.error")
                }
                switch page {
                case .home: welcome
                case .gate: gate
                case .prepare: prepare
                case .review: review
                case .practice: practice
                }
            }
            .frame(maxWidth: 660).padding(20).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .fontDesign(.rounded).foregroundStyle(ink).tint(green)
        .background(Color(red: 1, green: 0.968, blue: 0.932).ignoresSafeArea())
        .preferredColorScheme(.light)
        .onAppear {
            guard !started else { return }
            started = true
            restore()
            if owner?.lesson != nil, deck?.prompt != nil, !unreadable {
                colorKeys = true
                beginPractice()
            } else if owner?.newList == true && !unreadable && deck == nil {
                page = .prepare
            }
        }
        .onChange(of: file) { _, _ in
            deck = nil
            colorKeys = false
            paste = ""
            draft = WorksheetDraft(kind: .reading)
            kind = .reading
            unreadable = false
            home()
            returnToReview = false
            restore()
        }
        .sheet(isPresented: $showWeek) {
            if let deck { WorksheetWeekView(deck: deck) }
        }
        .onChange(of: phase) { _, value in
            if value != .active { promptBegan = nil }
            if value == .background { showWeek = false }
            if value == .background && page != .practice { home() }
        }
        .alert(tr("今のことばを入れ替えますか？","Replace this word list?"), isPresented: $replacing) {
            Button(tr("キャンセル","Cancel"), role: .cancel) {}
            Button(tr("入れ替える","Replace"), role: .destructive) { openReviewedList(allowReplacement: true) }
        } message: {
            Text(tr("今のリストの練習記録も入れ替わります。","This also replaces the practice history for this list."))
        }
    }

    private var title: String {
        switch page {
        case .home: return tr("ことば","My words")
        case .gate: return tr("おうちの方","Grown-ups")
        case .prepare: return tr("ことばを作る","Add a worksheet")
        case .review: return tr("ことばの確認","Check the words")
        case .practice: return tr("ことばの れんしゅう","Word practice")
        }
    }

    @ViewBuilder private var welcome: some View {
        art("words_t")
        if unreadable {
            mainButton(tr("もう一度読み込む","Retry opening"), "worksheet.retry", restore)
        } else {
            if let deck {
                if deck.pending.isEmpty {
                    Text(tr("この回は おしまい！","You finished this round!")).font(.title2.bold())
                    scores(deck)
                    if !deck.needsPractice.isEmpty {
                        mainButton(tr("ふくしゅうをチェック","Check for review"), "worksheet.due") {
                            var next = deck
                            next.startReview(now: Date())
                            if next.prompt == nil {
                                feedback = tr("つぎの日に また やってみよう！","Come back tomorrow for review.")
                            } else if persist(next) { beginPractice() }
                        }
                        if !feedback.isEmpty { Text(feedback) }
                    }
                    mainButton(tr("ぜんぶ もう一度","Practise the whole list again"), "worksheet.again") {
                        guard var next = self.deck, next.startFullPractice(), persist(next) else { return }
                        beginPractice()
                    }
                } else {
                    mainButton(tr("つづきから","Keep practising"), "worksheet.resume") { beginPractice() }
                }
                Button { showWeek = true } label: {
                    Label(tr("きろく ・ さいきんの 7 日間", "History · Last 7 days"), systemImage: "star.fill")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }.foregroundStyle(green).accessibilityIdentifier("worksheet.week")
            } else {
                Text(tr("学校のプリントで れんしゅうしよう","Practise words from school")).font(.title2.bold())
            }
            if owner?.lesson == nil {
                mainButton(tr("おうちの方","Grown-ups"), "worksheet.parent") {
                    typed = ""; error = ""; page = .gate
                }
            }
        }
    }

    private var gate: some View {
        WorksheetParentCheck {
            typed = ""; error = ""; page = returnToReview ? .review : .prepare
        }
    }

    private func scores(_ deck: WorksheetSession) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("ひとりで正解","Correct without help")).font(.headline)
            Text(tr("この回","This round") + "  \(deck.roundIndependentCorrect) / \(deck.roundAnswered)")
                .accessibilityIdentifier("worksheet.roundScore")
            Text(tr("これまでの合計","All attempts") + "  \(deck.independentCorrect) / \(deck.results.count)")
                .foregroundStyle(.secondary).accessibilityIdentifier("worksheet.allScores")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var prepare: some View {
        if let deck {
            VStack(alignment: .leading, spacing: 10) {
                scores(deck)
                if !deck.needsPractice.isEmpty {
                    Text(tr("もう一度","Practise again") + "  " + deck.needsPractice.joined(separator: " · "))
                        .accessibilityIdentifier("worksheet.weak")
                }
            }.frame(maxWidth: .infinity, alignment: .leading).worksheetPanel()
        }
        Picker(tr("練習方法","Exercise"), selection: $kind) {
            Text(tr("読み方","Reading")).tag(StudyKind.reading)
            Text(tr("つづり","Spelling")).tag(StudyKind.spelling)
            Text(tr("写し打ち","Copy")).tag(StudyKind.typing)
        }.pickerStyle(.segmented).accessibilityIdentifier("worksheet.kind")
        Text(kind == .reading ? tr("1行に1語。例　学校（がっこう）","One word per line. Example   学校（がっこう）") :
             kind == .spelling ? tr("ヒントと答えを表の2列からコピー。","Paste two columns, clue then answer. Add missing clues below.") :
                tr("1行に1語を入力。","Type one word or phrase per line."))
            .frame(maxWidth: .infinity, alignment: .leading)
        TextEditor(text: $paste).frame(minHeight: 140).worksheetPanel()
            .autocorrectionDisabled().textInputAutocapitalization(.never)
            .accessibilityLabel(Text(tr("宿題のことば","Worksheet text")))
            .accessibilityIdentifier("worksheet.paste")
        mainButton(tr("ことばを確認","Check words"), "worksheet.check") {
            do {
                draft = try WorksheetDraft(paste: paste, kind: kind)
                error = ""; returnToReview = true; page = .review
            } catch WorksheetProblem.tooLarge {
                self.error = tr("500行以内に分けてください。","Split the list into smaller groups of up to 500 rows.")
            } catch {
                self.error = tr("ことばを入力してください。","Enter some words first.")
            }
        }
    }

    private func issue(_ problem: WorksheetProblem) -> String {
        switch problem {
        case .duplicate(let line): return tr("\(line) 行目と同じです。","Same as row \(line).")
        case .ambiguousPrompt(let line): return tr("\(line) 行目と区別できるヒントを。","Use a different clue from row \(line).")
        case .tooManyColumns: return tr("余分な列を確認してください。","Check the extra columns.")
        case .invalidReading: return tr("読みをかなで入力してください。","Enter the reading in kana.")
        case .tooLarge: return tr("120文字までです。","Use up to 120 characters.")
        case .missingAnswer: return tr("答えを入れてください。","Add an answer.")
        default: return tr("答えとは別のヒントを入れてください。","Add a clue different from the answer.")
        }
    }

    private var review: some View {
        let errors = draft.problems()
        let count = draft.rows.filter(\.selected).count
        return VStack(spacing: 14) {
            Text(tr("選択 \(count) 語　要確認 \(errors.count) 行","\(count) selected · \(errors.count) to check"))
                .font(.headline).accessibilityIdentifier("worksheet.reviewCount")
            LazyVStack(spacing: 14) {
                ForEach(draft.rows.indices, id: \.self) { i in
                    row(i, problem: errors[draft.rows[i].line])
                }
            }
            mainButton(tr("\(count) 語でれんしゅう","Start with \(count) words"), "worksheet.start") {
                openReviewedList(allowReplacement: false)
            }.disabled(count == 0 || !errors.isEmpty).opacity(count == 0 || !errors.isEmpty ? 0.45 : 1)
            Button(tr("編集内容をテキストに戻す","Edit as text")) {
                paste = draft.rows.filter(\.selected).map { item in
                    ([item.cue, item.answer] + item.extraColumns).joined(separator: "\t")
                }.joined(separator: "\n")
                returnToReview = false
                page = .prepare
            }.frame(minHeight: 44)
        }
    }

    private func row(_ i: Int, problem: WorksheetProblem?) -> some View {
        let item = draft.rows[i]
        return VStack(alignment: .leading, spacing: 10) {
            Toggle(tr("\(item.line) 行目","Row \(item.line)"), isOn: $draft.rows[i].selected)
            if item.selected {
                TextField(tr("問題・ヒント","Word or clue"), text: $draft.rows[i].cue)
                    .accessibilityIdentifier("worksheet.cue.\(item.line)")
                TextField(tr("答え","Answer"), text: $draft.rows[i].answer)
                    .accessibilityIdentifier("worksheet.answer.\(item.line)")
                if let problem {
                    Text(issue(problem)).font(.callout.bold()).foregroundStyle(.red)
                    if problem == .tooManyColumns {
                        Text(item.extraColumns.joined(separator: " · "))
                        Button(tr("余分な列を除く","Remove extra columns")) { draft.rows[i].extraColumns = [] }
                            .frame(minHeight: 44)
                    }
                }
            }
        }.textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).autocorrectionDisabled().worksheetPanel()
    }

    private var systemAnswer: Binding<String> {
        Binding(get: { typed }, set: { next in
            if next.count > 720 || typed.count > 720 || next.count > typed.count + 1 {
                promptBegan = nil
            } else if next.difference(from: typed).insertions.count > 1 {
                promptBegan = nil
            }
            typed = next
        })
    }

    @ViewBuilder private var practice: some View {
        if let deck, let cue = deck.prompt {
            let guidance = deck.guidance(for: typed)
            ProgressView(value: Double(deck.roundTotal-deck.pending.count), total: Double(deck.roundTotal))
            Text(tr("あと \(deck.pending.count) 語","\(deck.pending.count) left")).font(.headline)
            if owner?.lesson?.course == .keys {
                Text(tr("左の人さし指は F、右の人さし指は J", "Left index finger on F, right index finger on J"))
                    .font(.headline).multilineTextAlignment(.center)
                    .accessibilityIdentifier("worksheet.homeFingers")
            } else if deck.sheet.kind == .reading {
                Text(tr("よみかたを ローマ字で うとう", "Type the reading in romaji")).font(.headline)
            }
            VStack(spacing: 12) {
                Text(cue).font(.system(size: 44, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center).accessibilityIdentifier("worksheet.prompt")
                if let guidance {
                    Text(FingerKeyboard.instruction(guidance, japanese: locale.language.languageCode?.identifier == "ja"))
                        .font(.headline).foregroundStyle(green)
                        .accessibilityIdentifier("worksheet.nextKey")
                }
                Button {
                    colorKeys.toggle()
                    focused = !colorKeys
                } label: {
                    Label(colorKeys ? tr("端末のキーボード", "System keyboard") : tr("ゆびいろキーボード", "Finger colors"),
                          systemImage: colorKeys ? "keyboard" : "hand.raised.fill")
                        .font(.subheadline.bold()).frame(minHeight: 44)
                }
                .accessibilityIdentifier("worksheet.changeKeyboard")
                if colorKeys {
                    Text(typed.isEmpty ? tr("ここに こたえが でるよ", "Your answer") : typed)
                        .font(.title3.monospaced().bold())
                        .foregroundStyle(typed.isEmpty ? Color.secondary : ink)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .accessibilityIdentifier("worksheet.typed")
                } else {
                    TextField(deck.sheet.kind == .reading ? tr("ローマ字で入力","Type in romaji") : tr("こたえ","Your answer"), text: systemAnswer)
                        .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                        .focused($focused).submitLabel(.done).onSubmit(grade)
                        .accessibilityIdentifier("worksheet.input")
                }
            }.worksheetPanel()
            if colorKeys {
                FingerKeyboardView(answer: $typed, requestedHint: guidance).padding(.horizontal, -12)
            }
            if guidance == nil, let progress = deck.readingProgress(typed), !typed.isEmpty, !typed.isReading, progress == .incorrect {
                Text(tr("ローマ字をかくにんしてね", "Check your typing.")).font(.callout)
            }
            if !feedback.isEmpty { Text(feedback).font(.headline) }
            mainButton(tr("こたえる","Check answer"), "worksheet.grade", grade)
                .disabled(typed.cleaned.isEmpty)
            Button(tr("ヒント","Hint")) { showHint() }.frame(minHeight: 44).disabled(deck.hintShown).accessibilityIdentifier("worksheet.hint")
        } else {
            art("cheer_t")
            Text(feedback).font(.headline)
            Text(tr("よく がんばったね！","Nice work!")).font(.title.bold())
            if let deck { scores(deck) }
            mainButton(tr("ことばに もどる","Back to words"), "worksheet.close", home)
        }
    }

    private func mainButton(_ title: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.title3.bold()).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(green, in: RoundedRectangle(cornerRadius: 20))
                .shadow(color: Color(red: 63/255.0, green: 86/255.0, blue: 0), radius: 0, y: 4)
        }.accessibilityIdentifier(id)
    }

    private func art(_ name: String) -> some View {
        Image(name, bundle: .module).resizable().scaledToFit().frame(maxHeight: 168).accessibilityHidden(true)
    }

    private func home() {
        focused = false; feedback = ""; typed = ""; error = ""
        page = .home; replacing = false
        showWeek = false; promptBegan = nil
    }

    private func showUnreadable() {
        home()
        deck = nil
        unreadable = true
        error = tr("記録を開けません。保存は止めています。", "Could not open this list. Saving is paused.")
    }

    private func restore() {
        do {
            if let owner {
                deck = try owner.library.load(child: owner.child, list: owner.list)
            } else if FileManager.default.fileExists(atPath: file.path) {
                deck = try WorksheetSession.load(from: file)
            } else if deck != nil || unreadable {
                showUnreadable()
                return
            }
            error = ""; unreadable = false
        } catch {
            showUnreadable()
        }
    }

    private func persist(_ next: WorksheetSession) -> Bool {
        guard !unreadable else { return false }
        do {
            if let owner {
                try owner.library.save(next, child: owner.child, list: owner.list, replacing: deck)
            } else {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try next.save(to: file)
            }
            deck = next; error = ""
            return true
        } catch WorksheetLibrary.Failure.stale {
            showUnreadable()
            self.error = tr("記録が変わりました。読み込み直してください。", "This list changed. Reload to see the latest work.")
            return false
        } catch is WorksheetLibrary.Failure {
            showUnreadable()
            return false
        } catch is WorksheetProblem {
            showUnreadable()
            return false
        } catch {
            self.error = tr("保存できません。もう一度お試しください。","Could not save. Please retry.")
            return false
        }
    }

    private func openReviewedList(allowReplacement: Bool) {
        guard page == .review, !unreadable else { return }
        do {
            let sheet = try draft.confirmed()
            let next: WorksheetSession
            if let existing = deck?.resumingSameList(sheet) {
                next = existing
            } else if deck == nil || allowReplacement {
                next = WorksheetSession(sheet)
            } else {
                replacing = true
                return
            }
            if persist(next) {
                paste = ""; draft = WorksheetDraft(kind: kind); returnToReview = false
                beginPractice()
            }
        } catch { self.error = tr("入力を見直してください。","Please check the words.") }
    }

    private func beginPractice() {
        typed = ""; feedback = ""; error = ""
        page = .practice; focused = !colorKeys
        promptBegan = .now
    }

    private func grade() {
        guard var next = deck, !typed.cleaned.isEmpty else { return }
        do {
            let seconds = promptBegan.map { start -> Double in
                let duration = start.duration(to: .now).components
                return Double(duration.seconds) + Double(duration.attoseconds) / 1e18
            }
            promptBegan = nil
            let correct = try next.answer(typed, now: Date(), elapsedSeconds: seconds)
            guard persist(next) else { return }
            typed = ""
            feedback = correct ? tr("せいかい！","Correct!") : tr("また れんしゅうしよう","Saved for review.")
            focused = !colorKeys && next.prompt != nil
            if next.prompt != nil { promptBegan = .now }
        } catch { self.error = tr("もう一度入力してね。","Try again.") }
    }

    private func showHint() {
        guard var next = deck, !next.hintShown, (try? next.requestHint()) != nil else { return }
        _ = persist(next)
    }
}

private extension View {
    func worksheetPanel() -> some View {
        self.padding(16).background(Color.white, in: RoundedRectangle(cornerRadius: 24))
            .shadow(color: Color(red: 240/255.0, green: 220/255.0, blue: 211/255.0), radius: 0, y: 4)
    }
}
#endif
