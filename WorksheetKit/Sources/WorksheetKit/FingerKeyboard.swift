import Foundation

enum FingerKeyboard {
    enum Finger: String, CaseIterable, Hashable {
        case little, ring, middle, index
    }

    static let rows = ["qwertyuiop", "asdfghjkl;", "zxcvbnm,.-"]

    static func finger(_ key: Character) -> Finger? {
        switch key {
        case "q", "a", "z", "p", ";", "-": return .little
        case "w", "s", "x", "o", "l", ".": return .ring
        case "e", "d", "c", "i", "k", ",": return .middle
        case "r", "t", "f", "g", "v", "b", "y", "u", "h", "j", "n", "m": return .index
        default: return nil
        }
    }

    static func instruction(_ guide: WorksheetSession.Guidance, japanese: Bool) -> String {
        switch guide {
        case .erase: return japanese ? "ひとつ けそう" : "Delete the last character"
        case .ready: return japanese ? "こたえを たしかめよう" : "Check your answer"
        case .system(let c): return (japanese ? "端末のキーボードで " : "Use the system keyboard for ") + String(c)
        case .key(" "): return japanese ? "スペース" : "Space"
        case .key("'"): return japanese ? "アポストロフィ" : "Apostrophe"
        case .key(let key):
            let left = "qwertasdfgzxcvb".contains(key)
            let hand = japanese ? (left ? "左の" : "右の") : (left ? "Left " : "Right ")
            let name: String
            switch finger(key) {
            case .little: name = japanese ? "小ゆび" : "little finger"
            case .ring: name = japanese ? "くすりゆび" : "ring finger"
            case .middle: name = japanese ? "中ゆび" : "middle finger"
            case .index: name = japanese ? "人さしゆび" : "index finger"
            case nil: return String(key)
            }
            return hand + name + " · " + String(key).uppercased()
        }
    }

    enum Stroke: Equatable {
        case key(Character), backspace
    }

    static func apply(_ stroke: Stroke, to answer: inout String) {
        switch stroke {
        case .backspace:
            if !answer.isEmpty { answer.removeLast() }
        case .key(let key):
            guard answer.count < 720, finger(key) != nil || key == " " || key == "'" else { return }
            answer.append(key)
        }
    }
}

#if os(iOS)
import SwiftUI

struct FingerKeyboardView: View {
    @Binding var answer: String
    let requestedHint: WorksheetSession.Guidance?
    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var ja: Bool { locale.language.languageCode?.identifier == "ja" }
    private var large: Bool { sizeClass == .regular }
    private var gap: CGFloat { large ? 6 : 3 }

    private func fill(_ finger: FingerKeyboard.Finger?) -> Color {
        switch finger {
        case .little: return Color(red: 247/255.0, green: 179/255.0, blue: 194/255.0)
        case .ring: return Color(red: 246/255.0, green: 215/255.0, blue: 118/255.0)
        case .middle: return Color(red: 169/255.0, green: 208/255.0, blue: 242/255.0)
        case .index: return Color(red: 197/255.0, green: 222/255.0, blue: 126/255.0)
        case nil: return .white
        }
    }

    private func fingerName(_ finger: FingerKeyboard.Finger?) -> String {
        switch finger {
        case .little: return ja ? "小ゆび" : "Little finger"
        case .ring: return ja ? "くすりゆび" : "Ring finger"
        case .middle: return ja ? "中ゆび" : "Middle finger"
        case .index: return ja ? "人さしゆび" : "Index finger"
        case nil: return ""
        }
    }

    var body: some View {
        VStack(spacing: gap + 2) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    ForEach(FingerKeyboard.Finger.allCases, id: \.self) { finger in
                        legend(finger)
                    }
                }.fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 4) {
                    HStack { legend(.little); legend(.ring) }
                    HStack { legend(.middle); legend(.index) }
                }
            }
            ForEach(FingerKeyboard.rows.indices, id: \.self) { i in
                HStack(spacing: gap) {
                    ForEach(Array(FingerKeyboard.rows[i]), id: \.self) { key in
                        let finger = FingerKeyboard.finger(key)
                        let title = String(key).uppercased()
                        let lit = requestedHint == .key(key)
                        Button { press(.key(key)) } label: {
                            Text(title)
                                .font(.system(size: large ? 23 : 17, weight: .heavy, design: .rounded))
                                .frame(minWidth: 0, maxWidth: .infinity, minHeight: large ? 54 : 44)
                                .background(fill(finger), in: RoundedRectangle(cornerRadius: 9))
                                .overlay(alignment: .bottom) {
                                    if key == "f" || key == "j" {
                                        Capsule().frame(width: 13, height: 3).padding(.bottom, 5)
                                    }
                                }
                                .overlay {
                                    if lit { RoundedRectangle(cornerRadius: 9).strokeBorder(lineWidth: 3) }
                                }
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text(title))
                        .accessibilityHint(Text(fingerName(finger)))
                        .accessibilityAddTraits(lit ? .isSelected : [])
                        .accessibilityIdentifier("worksheet.key." + String(key))
                    }
                }
                .padding(.leading, CGFloat(i) * (large ? 12 : 4))
            }
            HStack(spacing: gap) {
                Button { press(.key("'")) } label: {
                    Text("'").font(.title.bold()).frame(minWidth: 50, minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(ja ? "アポストロフィ" : "Apostrophe"))
                .overlay {
                    if requestedHint == .key("'") { RoundedRectangle(cornerRadius: 9).strokeBorder(lineWidth: 3) }
                }
                .accessibilityAddTraits(requestedHint == .key("'") ? .isSelected : [])
                .accessibilityIdentifier("worksheet.apostrophe")
                Button { press(.key(" ")) } label: {
                    Text(ja ? "スペース" : "Space").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .overlay {
                    if requestedHint == .key(" ") { RoundedRectangle(cornerRadius: 9).strokeBorder(lineWidth: 3) }
                }
                .accessibilityAddTraits(requestedHint == .key(" ") ? .isSelected : [])
                .accessibilityIdentifier("worksheet.space")
                Button { press(.backspace) } label: {
                    Image(systemName: "delete.left").font(.title2)
                        .frame(minWidth: 58, minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(ja ? "一文字けす" : "Delete last character"))
                .overlay {
                    if requestedHint == .erase { RoundedRectangle(cornerRadius: 9).strokeBorder(lineWidth: 3) }
                }
                .accessibilityAddTraits(requestedHint == .erase ? .isSelected : [])
                .accessibilityIdentifier("worksheet.erase")
                .disabled(answer.isEmpty)
            }
            .background(.white, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 5).padding(.vertical, 9)
        .background(Color(red: 243/255.0, green: 231/255.0, blue: 221/255.0), in: RoundedRectangle(cornerRadius: 20))
    }

    private func legend(_ finger: FingerKeyboard.Finger) -> some View {
        HStack(spacing: 3) {
            Circle().fill(fill(finger)).frame(width: 12, height: 12)
                .overlay(Circle().stroke(.primary.opacity(0.25), lineWidth: 1))
            Text(fingerName(finger)).font(.caption.bold())
        }
    }

    private func press(_ stroke: FingerKeyboard.Stroke) {
        var next = answer
        FingerKeyboard.apply(stroke, to: &next)
        answer = next
    }
}
#endif
