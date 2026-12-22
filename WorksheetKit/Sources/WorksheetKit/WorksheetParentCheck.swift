#if os(iOS)
import SwiftUI

struct WorksheetParentCheck: View {
    let onSuccess: () -> Void
    @Environment(\.locale) private var locale
    @State private var left = Int.random(in: 12...49)
    @State private var right = Int.random(in: 11...49)
    @State private var answer = ""
    @State private var failed = false
    @AppStorage("worksheet.gate.failures") private var attempts = 0
    @AppStorage("worksheet.gate.retryAt") private var retryAt = 0.0

    private var ja: Bool { locale.language.languageCode?.identifier == "ja" }

    var body: some View {
        VStack(spacing: 16) {
            Text(ja ? "次の計算に答えてください。" : "Solve this sum to continue.")
            Text("\(left) + \(right) = ?").font(.largeTitle.bold())
                .accessibilityIdentifier("worksheet.challenge")
            TextField(ja ? "答え" : "Answer", text: $answer)
                .keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("worksheet.sum")
            if failed {
                Text(message).foregroundStyle(.red)
                    .accessibilityIdentifier("worksheet.gateMessage")
            }
            Button(action: verify) {
                Text(ja ? "確認" : "Continue")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(answer.isEmpty)
            .accessibilityIdentifier("worksheet.unlock")
        }
    }

    private var message: String {
        if retryAt > Date().timeIntervalSince1970 {
            return ja ? "30秒たってからもう一度。" : "Wait 30 seconds, then try again."
        }
        return ja ? "もう一度お試しください。" : "Please try again."
    }

    private func verify() {
        let now = Date().timeIntervalSince1970
        guard now >= retryAt else { failed = true; answer = ""; return }
        let correct = Int(answer.cleaned) == left + right
        answer = ""
        if correct {
            attempts = 0
            retryAt = 0
            onSuccess()
        } else {
            attempts += 1
            if attempts >= 3 {
                attempts = 0
                retryAt = now + 30
            }
            failed = true
        }
    }
}
#endif
