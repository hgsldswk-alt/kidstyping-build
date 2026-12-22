#if os(iOS)
import SwiftUI
import Foundation

public struct FamilyHome: View {
    private enum Route: Hashable {
        case child(UUID)
        case maker(UUID, Bool)
        case words(UUID, UUID, Bool)
    }
    private struct Creation: Identifiable {
        let id = UUID()
        let child: UUID?
        var rename = false
    }

    private struct Exchange: Identifiable {
        let id = UUID()
        let child: UUID
        let reply: PracticeCard?
    }
    @State private var exchange: Exchange?
    private let library: WorksheetLibrary
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var phase
    @State private var children: [WorksheetLibrary.Child] = []
    @State private var path = [Route]()
    @State private var failed = false
    @State private var creator: Creation?
    @State private var japaneseLessons: Bool?
    @State private var lessonError = false
    @State private var loaded = false
    private var ja: Bool { locale.language.languageCode?.identifier == "ja" }
    private let ink = Color(red: 68/255.0, green: 8/255.0, blue: 0)
    private let green = Color(red: 83/255.0, green: 116/255.0, blue: 0)
    private let cream = Color(red: 1, green: 0.968, blue: 0.932)

    public init(directory: URL) { library = WorksheetLibrary(directory: directory) }

    private func tr(_ ja: String, _ en: String) -> String {
        locale.language.languageCode?.identifier == "ja" ? ja : en
    }

    public var body: some View {
        NavigationStack(path: $path) {
            picker.navigationDestination(for: Route.self) { route in
                switch route {
                case .maker(let id, let japanese):
                    WordMakerView(library: library, child: id, japanese: japanese)
                        .id(id)
                case .child(let id):
                    if let child = children.first(where: { $0.id == id }) {
                        lists(for: child)
                    } else { unavailable }
                case .words(let id, let list, let fresh):
                    if let child = children.first(where: { $0.id == id }),
                       let entry = child.lists.first(where: { $0.id == list }) {
                        WorksheetFlow(library: library, child: id, list: list, newList: fresh, lesson: entry.lesson)
                            .id(list)
                            .navigationTitle(child.nickname + " · " + child.displayTitle(for: entry))
                            .navigationBarTitleDisplayMode(.inline)
                    } else { unavailable }
                }
            }
        }
        .tint(green)
        .fontDesign(.rounded)
        .preferredColorScheme(.light)
        .onAppear { reload() }
        .onChange(of: phase) { _, value in
            if value == .background { creator = nil; exchange = nil }
        }
        .alert(tr("れんしゅうを 開けませんでした", "Could not open this practice"), isPresented: $lessonError) {
            Button("OK") { reload() }
        } message: {
            Text(tr("もとの きろくは のこしています。", "Existing practice has been left alone."))
        }
        .sheet(item: $exchange) { request in
            if let child = children.first(where: { $0.id == request.child }) {
                PracticeExchangeView(initial: request.reply ?? PracticeCard((japaneseLessons ?? ja) ? .jaAnimals : .enAnimals),
                                     returning: request.reply != nil,
                                     existing: Set(child.lists.compactMap { $0.lessonKey })) { card in
                    guard exchange?.id == request.id, phase == .active, path.last == .child(child.id)
                    else { throw WorksheetLibrary.Failure.stale }
                    let item = try library.open(card.lesson, for: child.id)
                    exchange = nil
                    reload()
                    if !failed { path = [.child(child.id), .words(child.id, item.id, false)] }
                }
                .tint(green)
            }
        }
        .sheet(item: $creator) { request in
            FamilyCreation(isChild: request.child == nil || request.rename, rename: request.rename) { name in
                guard creator?.id == request.id, phase != .background else {
                    throw WorksheetLibrary.Failure.stale
                }
                if request.rename, let id = request.child {
                    try library.rename(id, to: name)
                    creator = nil
                    reload()
                } else if let id = request.child {
                    let item = try library.addList(name, to: id)
                    creator = nil
                    reload()
                    if !failed { path = [.child(id), .words(id, item.id, true)] }
                } else {
                    let child = try library.addChild(name)
                    creator = nil
                    reload()
                    if !failed { path = [.child(child.id)] }
                }
            }
            .tint(green)
        }
    }

    private var picker: some View {
        ScrollView {
            VStack(spacing: 20) {
                if !loaded {
                    ProgressView()
                } else if failed {
                    unavailable
                } else {
                    Text(children.isEmpty ? tr("F と J から はじめよう", "Start with F and J") :
                         tr("だれが れんしゅうする？", "Who is practising?"))
                        .font(.largeTitle.bold()).multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("worksheet.who")
                    if children.isEmpty {
                        Image("words_t", bundle: .module).resizable().scaledToFit()
                            .frame(maxHeight: 155).accessibilityHidden(true)
                        Text(tr("左の人さし指は F、右の人さし指は J", "Left index finger on F, right index finger on J"))
                            .font(.headline).multilineTextAlignment(.center)
                        Button {
                            guard path.isEmpty, children.isEmpty else { return }
                            do {
                                let child = try library.newLearner(japanese: ja)
                                open(StarterLesson(.keys), child: child.id)
                            } catch { reload(); lessonError = true }
                        } label: {
                            Label(tr("はじめる", "Start practising"), systemImage: "keyboard.fill")
                                .font(.title3.bold()).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 58)
                                .background(green, in: RoundedRectangle(cornerRadius: 20))
                        }
                        .accessibilityIdentifier("worksheet.startNow")
                        Text(tr("名前は あとで つけられます", "You can choose a nickname later."))
                            .font(.subheadline)
                    } else {
                        Text(tr("じぶんの マークを おしてね", "Tap your picture."))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 138, maximum: 244), spacing: 14)], spacing: 16) {
                            ForEach(children) { child in
                                Button { path = [.child(child.id)] } label: {
                                    VStack(spacing: 9) {
                                        Text(child.symbol).font(.system(size: 56))
                                        Text(child.nickname).font(.title3.bold()).lineLimit(2)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 148)
                                    .padding(.horizontal, 8)
                                    .background(.white, in: RoundedRectangle(cornerRadius: 24))
                                    .shadow(color: .brown.opacity(0.15), radius: 0, y: 4)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(child.nickname))
                                .accessibilityIdentifier("worksheet.child." + child.id.uuidString)
                            }
                        }
                    }
                    Text(tr("きろくは この たんまつに のこります", "Your practice stays on this device."))
                        .font(.footnote).foregroundStyle(.secondary)
                    addButton(for: nil)
                }
            }.frame(maxWidth: 680).padding(20).padding(.top, 34).frame(maxWidth: .infinity)
        }.background(cream.ignoresSafeArea()).foregroundStyle(ink)
    }

    private func lists(for child: WorksheetLibrary.Child) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(child.symbol + " " + child.nickname).font(.title.bold())
                    .accessibilityIdentifier("worksheet.currentChild")
                Button { path.append(.maker(child.id, japaneseLessons ?? ja)) } label: {
                    Label(tr("もんだいを つくろう", "Little Quiz Maker"), systemImage: "wand.and.stars")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("worksheet.maker")
                starterRows(for: child)
                Text(tr("じぶんの ことば", "My worksheets")).font(.title2.bold())
                ForEach(child.lists.filter { $0.lesson?.part != .all }) { list in
                    Button { path.append(.words(child.id, list.id, false)) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "book.closed.fill").foregroundStyle(green)
                            Text(child.displayTitle(for: list)).font(.title3.bold()).multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(green)
                        }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(child.displayTitle(for: list)))
                    .accessibilityIdentifier("worksheet.list." + list.id.uuidString)
                    if let lesson = list.lesson, let card = PracticeCard(lesson: lesson) {
                        Button { exchange = Exchange(child: child.id, reply: card.swapped) } label: {
                            Label(tr("おうちの方へ · 別の3問を返す", "Grown-ups · Send back three different words"),
                                  systemImage: "arrowshape.turn.up.left.fill")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }.accessibilityIdentifier("worksheet.replyCard")
                    }
                }
                Button { exchange = Exchange(child: child.id, reply: nil) } label: {
                    Label(tr("おうちの方へ · 3問を共有・受け取り", "Grown-ups · Share or receive 3 words"),
                          systemImage: "lock.fill").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                }.foregroundStyle(green).accessibilityIdentifier("worksheet.exchange")
                addButton(for: child.id)
                Button { creator = Creation(child: child.id, rename: true) } label: {
                    Label(tr("ニックネームを かえる", "Change nickname"), systemImage: "lock.fill")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.accessibilityIdentifier("worksheet.rename")
            }.frame(maxWidth: 650).padding(20).frame(maxWidth: .infinity)
        }
        .background(cream.ignoresSafeArea()).foregroundStyle(ink)
        .navigationTitle(tr("ことば", "My worksheets")).navigationBarTitleDisplayMode(.inline)
    }

    private func open(_ lesson: StarterLesson, child: UUID) {
        do {
            let item = try library.open(lesson, for: child)
            reload()
            if !failed { path = [.child(child), .words(child, item.id, false)] }
        } catch { reload(); lessonError = true }
    }

    private func starterRows(for child: WorksheetLibrary.Child) -> some View {
        let useJapanese = japaneseLessons ?? ja
        return VStack(alignment: .leading, spacing: 10) {
            Text(tr("れんしゅう", "Practice")).font(.title2.bold())
            HStack(spacing: 10) {
                ForEach([true, false], id: \.self) { isJP in
                    Button { japaneseLessons = isJP } label: {
                        Text(isJP ? "日本語" : "English").font(.headline)
                            .foregroundStyle(useJapanese == isJP ? Color.white : ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(useJapanese == isJP ? green : Color.white, in: Capsule())
                    }
                    .accessibilityAddTraits(useJapanese == isJP ? .isSelected : [])
                    .accessibilityIdentifier(isJP ? "worksheet.lessonsJA" : "worksheet.lessonsEN")
                }
            }
            ForEach([StarterCourse.keys] + StarterCourse.choices(japanese: useJapanese), id: \.self) { course in
                let lesson = StarterLesson(course)
                let hasRecord = child.lists.contains { $0.lessonKey == lesson.key }
                Button { open(lesson, child: child.id) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: course == .keys ? "keyboard" : "book.fill").foregroundStyle(green)
                        Text(course.title).font(.headline)
                        Spacer()
                        Text(hasRecord ? tr("きろくあり", "Saved") : tr("6 もん", "6 items"))
                            .font(.footnote)
                        Image(systemName: "chevron.right").foregroundStyle(green)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 54)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain).accessibilityLabel(Text(course.title))
                .accessibilityIdentifier("worksheet.course." + course.rawValue)
            }
        }
    }

    private func addButton(for child: UUID?) -> some View {
        Button { creator = Creation(child: child) } label: {
            Label(child == nil ? tr("おうちの方へ · ひとり追加", "Grown-ups · Add a child") :
                    tr("おうちの方へ · ことばを追加", "Grown-ups · Add a worksheet"), systemImage: "lock.fill")
                .font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                .background(.white, in: RoundedRectangle(cornerRadius: 18))
        }
        .foregroundStyle(green)
        .accessibilityIdentifier(child == nil ? "worksheet.addChild" : "worksheet.addList")
    }

    private var unavailable: some View {
        VStack(spacing: 16) {
            Text(tr("きろくを よみこめません。もとのデータは のこしています。",
                    "Unable to open the library. Existing files have been left alone."))
            Button(tr("もう一度", "Retry")) { path = []; reload() }
                .buttonStyle(.bordered).accessibilityIdentifier("worksheet.retryLibrary")
        }.padding()
    }

    private func reload() {
        defer { loaded = true }
        do {
            children = try library.children()
            failed = false
        } catch {
            path = []
            failed = true
            children = []
        }
    }
}

private struct FamilyCreation: View {
    let isChild: Bool
    let rename: Bool
    let create: (String) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var verified = false
    @State private var name = ""
    @State private var error = ""

    private var ja: Bool { locale.language.languageCode?.identifier == "ja" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if verified {
                        TextField(isChild ? (ja ? "ニックネーム" : "Nickname") : (ja ? "ことばの名前" : "Worksheet name"),
                                  text: $name)
                            .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                            .accessibilityIdentifier("worksheet.newName")
                        if !error.isEmpty { Text(error).foregroundStyle(.red).accessibilityIdentifier("worksheet.nameError") }
                        Button(action: save) {
                            Text(rename ? (ja ? "保存" : "Save") : (ja ? "追加" : "Add")).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("worksheet.confirmNew")
                        .disabled(name.cleaned.isEmpty)
                    } else { WorksheetParentCheck { verified = true } }
                }.frame(maxWidth: 520).padding(20).frame(maxWidth: .infinity)
            }
            .navigationTitle(ja ? "おうちの方" : "Grown-ups")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ja ? "閉じる" : "Close") { dismiss() }
                }
            }
        }
    }

    private func save() {
        do { try create(name) }
        catch WorksheetLibrary.Failure.duplicateName {
            self.error = ja ? "同じ名前があります。別の名前をつけてください。" : "That name is already used. Choose a different one."
        } catch WorksheetLibrary.Failure.invalidName {
            self.error = ja ? "名前は48文字までです。" : "Use a name of up to 48 characters."
        } catch {
            self.error = ja ? "保存できません。やり直してください。" : "Could not save. Please retry."
        }
    }
}
#endif
