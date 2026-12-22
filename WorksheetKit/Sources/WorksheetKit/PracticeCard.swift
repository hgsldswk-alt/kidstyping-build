import Foundation
import CryptoKit

struct PracticeCard: Equatable {
    let course: StarterCourse
    let second: Bool

    init(_ course: StarterCourse, second: Bool = false) {
        self.course = course
        self.second = second
    }

    init?(lesson: StarterLesson) {
        guard lesson.part != .all else { return nil }
        self.init(lesson.course, second: lesson.part == .b)
    }

    var lesson: StarterLesson { StarterLesson(course, part: second ? .b : .a) }
    var swapped: Self { Self(course, second: !second) }

    var prompts: [String] {
        lesson.rows.map { String($0.prefix { $0 != "\t" }) }
    }

    var japanese: Bool { course.kind == .reading }

    var instruction: String {
        switch course {
        case .keys: return "Left index finger on F. Right index finger on J."
        case .enRiddles: return "Say the answer, then spell it aloud."
        case .jaAnimals, .jaSchool, .jaNature: return "よみかたを ローマ字で かいてみよう。"
        default: return "Read each word, cover it, then spell it aloud."
        }
    }

    var code: String {
        let raw = (["three", lesson.key, course.kind.rawValue] + prompts).joined(separator: "\n")
        let id = Data(SHA256.hash(data: Data(raw.utf8)).prefix(12))
        let body = id.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "TK1:" + body
    }

    static let appName = "KidsTyping"

    private var questionLines: [String] {
        prompts.enumerated().map { "\($0.offset + 1). \($0.element)" }
    }

    var publicText: String {
        ([Self.appName, lesson.title, instruction] + questionLines + [code]).joined(separator: "\n")
    }

    private var legacyText: String {
        let oldTitle = course == .jaSchool ? "がっこう" + (second ? " · B" : " · A") : lesson.title
        return ([oldTitle, instruction] + questionLines + [code]).joined(separator: "\n")
    }

    static let available: [PracticeCard] = StarterCourse.allCases.flatMap {
        [PracticeCard($0), PracticeCard($0, second: true)]
    }

    init?(code: String) {
        guard code.utf8.count <= 512 else { return nil }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.replacingOccurrences(of: "\r\n", with: "\n")
        guard let exact = Self.available.first(where: {
            $0.code.utf8.elementsEqual(normalized.utf8) ||
            $0.publicText.utf8.elementsEqual(normalized.utf8) ||
            $0.legacyText.utf8.elementsEqual(normalized.utf8)
        })
        else { return nil }
        self = exact
    }
}

#if os(iOS)
import SwiftUI
import PhotosUI
import CoreTransferable
import UniformTypeIdentifiers
import UIKit

struct PracticeExchangeView: View {
    let initial: PracticeCard
    let returning: Bool
    let existing: Set<String>
    let accept: (PracticeCard) throws -> Void

    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var authorized = false
    @State private var selected: PracticeCard?
    @State private var reading = false
    @State private var raw = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var scanning = false
    @State private var preview: PracticeCard?
    @State private var errorMessage = ""
    @FocusState private var focused: Bool
    private var ja: Bool { locale.language.languageCode?.identifier == "ja" }
    private var chosen: PracticeCard { selected ?? initial }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !authorized {
                        WorksheetParentCheck { authorized = true }
                    } else if reading {
                        receive
                    } else {
                        send
                    }
                    if !errorMessage.isEmpty {
                        Text(errorMessage).foregroundStyle(.red).accessibilityIdentifier("worksheet.cardError")
                    }
                }
                .padding(20).frame(maxWidth: 540).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(ja ? "おうちの方へ · 3問" : "Grown-ups · Three words")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ja ? "閉じる" : "Close") { dismiss() }
                        .accessibilityIdentifier("worksheet.cardClose")
                }
            }
        }
        .onChange(of: phase) { _, next in
            if next == .background {
                authorized = false
                preview = nil
                selectedPhoto = nil
                raw = ""
                dismiss()
            }
        }
    }

    @ViewBuilder private var send: some View {
        Button { reading = true; raw = ""; preview = nil; errorMessage = "" } label: {
            Label(ja ? "コードを受け取る · 無料" : "Receive a code · Free", systemImage: "tray.and.arrow.down")
                .frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.bordered).accessibilityIdentifier("worksheet.receiveCard")
        Text(returning ? (ja ? "別の3問を返す" : "Three different words to send back") :
                (ja ? "3問をいっしょに練習" : "Practise three words together"))
            .font(.title2.bold())
        Text(ja ? "アプリの問題だけを共有します。名前・成績・自分のことばは含まれません。" :
             "Only built-in questions are included. No names, scores or personal worksheets.")
            .font(.callout)
        if !returning {
            Picker(ja ? "問題" : "Choose a set",
                   selection: Binding(get: { chosen.course }, set: { selected = PracticeCard($0) })) {
                ForEach(StarterCourse.allCases, id: \.self) { course in
                    Text(course.title).tag(course)
                }
            }.pickerStyle(.menu)
        }
        Text(ja ? "保護者用の答え · 画像には含まれません" : "Grown-up review · Answers stay off the card")
            .font(.footnote)
        content(chosen)
        if !returning {
            Button(ja ? "ほかの3問" : "Swap all three") { selected = chosen.swapped }
                .frame(minHeight: 44).accessibilityIdentifier("worksheet.swapThree")
        }
        PublicCardPreview(card: chosen, ja: ja).id(chosen.lesson.key)
        Text(ja ? "コードだけ共有する" : "Code only").font(.headline)
        Text(chosen.code).font(.caption.monospaced()).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("worksheet.cardCode")
        ShareLink(item: chosen.code) {
            Label(ja ? "コードを共有" : "Share practice code", systemImage: "square.and.arrow.up")
                .frame(maxWidth: .infinity, minHeight: 48)
        }.buttonStyle(.bordered).accessibilityIdentifier("worksheet.shareCard")
        ShareLink(item: chosen.publicText) {
            Label(ja ? "3問とコードをテキストで共有" : "Share questions and code as text", systemImage: "text.alignleft")
                .frame(maxWidth: .infinity, minHeight: 44)
        }.accessibilityIdentifier("worksheet.shareText")
    }

    private func content(_ card: PracticeCard) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(card.lesson.title).font(.title3.bold()).accessibilityIdentifier("worksheet.cardTitle")
            ForEach(Array(card.lesson.rows.enumerated()), id: \.offset) { i, row in
                Divider()
                Text("\(i + 1).  " + row.replacingOccurrences(of: "\t", with: "   →   "))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 1, green: 0.968, blue: 0.932), in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder private var receive: some View {
        if let preview {
            let prior = existing.contains(preview.lesson.key)
            Text(ja ? "取り込む前に確認" : "Check before opening").font(.headline)
            content(preview)
            Text(prior ? (ja ? "すでにあります。練習の続きから開きます。" : "Already saved. Your progress will be kept.") :
                    (ja ? "新しい3問です。今の記録は変わりません。" : "A separate set. Existing worksheets will stay as they are."))
                .accessibilityIdentifier("worksheet.cardStatus")
            Button {
                guard authorized, phase == .active else { return }
                do { try accept(preview) }
                catch { errorMessage = ja ? "記録を開けません。元の記録はそのままです。" :
                    "Could not open this set. Existing records have been left alone." }
            } label: {
                Text(prior ? (ja ? "つづきから" : "Continue") : (ja ? "無料で受け取る" : "Open for free"))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent).accessibilityIdentifier("worksheet.confirmCard")
            Button(ja ? "やめる" : "Cancel") { dismiss() }
                .frame(minHeight: 44).accessibilityIdentifier("worksheet.cancelCard")
        } else {
            PhotosPicker(selection: $selectedPhoto, matching: .images) {
                Label(ja ? "写真から QR コードを読む" : "Read a QR code from Photos", systemImage: "photo")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered).disabled(scanning).accessibilityIdentifier("worksheet.scanCard")
            .task(id: selectedPhoto) {
                guard let item = selectedPhoto, authorized else { return }
                scanning = true
                errorMessage = ""
                defer { scanning = false; selectedPhoto = nil }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        throw WorksheetProblem.invalidSave
                    }
                    try Task.checkCancellation()
                    let result = try await Task.detached(priority: .userInitiated) {
                        try PracticeCardImage.read(data)
                    }.value
                    try Task.checkCancellation()
                    guard authorized, reading, selectedPhoto == item, phase != .background, preview == nil else { return }
                    raw = ""
                    preview = result
                } catch {
                    if !Task.isCancelled {
                        errorMessage = ja ? "3問のQRコードを1つだけ選んでください。" :
                            "Choose an image with just one supported practice code."
                    }
                }
            }
            if scanning { ProgressView() }
            Text(ja ? "TK1 コードを貼り付けてください" : "Paste a TK1 code").font(.headline)
            Button {
                if let text = UIPasteboard.general.string, text.contains("TK1") { raw = text }
            } label: {
                Label(ja ? "コピーしたコードを貼る" : "Paste copied code", systemImage: "doc.on.clipboard")
            }
            .accessibilityIdentifier("worksheet.pasteFromClipboard")
            TextField("TK1:", text: $raw, axis: .vertical)
                .lineLimit(2...5).focused($focused).textFieldStyle(.roundedBorder)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .accessibilityIdentifier("worksheet.pasteCard")
            Button {
                focused = false
                guard let card = PracticeCard(code: raw) else {
                    errorMessage = ja ? "コードを読めません。もう一度確認してください。" :
                        "Code not recognised. Check it and try again."
                    return
                }
                raw = ""
                errorMessage = ""
                preview = card
            } label: {
                Text(ja ? "3問を確認" : "Preview three words").frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent).disabled(scanning).accessibilityIdentifier("worksheet.previewCard")
        }
    }
}

struct CardPNG: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { (entry: CardPNG) in entry.data }
            .suggestedFileName("ThreeWords.png")
    }
}

private struct PublicCardPreview: View {
    let card: PracticeCard
    let ja: Bool
    @State private var encoded: Data?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ja ? "相手に届くカード" : "What they’ll receive").font(.headline)
            if let encoded, let bitmap = UIImage(data: encoded) {
                let picture = Image(uiImage: bitmap)
                picture.resizable().scaledToFit().frame(maxWidth: 450)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .accessibilityLabel(Text(verbatim: [PracticeCard.appName, card.lesson.title, card.instruction + " " + card.prompts.joined(separator: ", ")].joined(separator: ". ")))
                    .accessibilityIdentifier("worksheet.cardPicture")
                ShareLink(item: CardPNG(data: encoded), preview: SharePreview(card.lesson.title, image: picture)) {
                    Label(ja ? "3問の画像を共有" : "Share picture card", systemImage: "photo")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }.buttonStyle(.borderedProminent).accessibilityIdentifier("worksheet.sharePicture")
            } else if failed {
                Text(ja ? "画像を作れません。テキストで共有できます。" :
                    "Picture unavailable. You can still share the questions as text.")
            } else { ProgressView() }
        }
        .task(id: card.lesson.key) {
            let value = card
            let file = await Task.detached(priority: .userInitiated) {
                PracticeCardImage.picturePNG(value)
            }.value
            guard !Task.isCancelled else { return }
            encoded = file
            failed = file == nil
        }
    }
}
#endif
