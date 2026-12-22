import Combine
import Foundation
import StoreKit
import SwiftUI

@MainActor
final class GamePurchase: ObservableObject {
    static let productID = "com.hgsldswk.kidstyping.pro"
    static let freeIslands = 2

    @Published private(set) var unlocked = false
    @Published private(set) var product: Product?
    @Published private(set) var busy = false
    @Published var message: String?
    private var listener: Task<Void, Never>?
    private var revision = 0
    private let testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")

    init() {
        if testing && ProcessInfo.processInfo.arguments.contains("-pro") { unlocked = true }
    }

    deinit { listener?.cancel() }

    func start() async {
        guard !testing else { return }
        if listener == nil {
            listener = Task { [weak self] in
                for await result in StoreKit.Transaction.updates {
                    guard !Task.isCancelled else { return }
                    if case .verified(let t) = result, t.productID == Self.productID { await self?.apply(t) }
                }
            }
        }
        await refresh()
    }

    private func refresh() async {
        revision += 1
        let stamp = revision
        var has = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.productID, t.productType == .nonConsumable,
               t.revocationDate == nil, !t.isUpgraded { has = true }
        }
        if revision == stamp { unlocked = has }
    }

    func loadProduct() async {
        guard !testing, product == nil, !busy else { return }
        busy = true
        defer { busy = false }
        product = try? await Product.products(for: [Self.productID]).first { $0.type == .nonConsumable }
    }

    func buy(_ t: GameText) async {
        guard !busy else { return }
        if product == nil { await loadProduct() }
        guard let product else { message = t("ストアに つながりません", "Can't reach the App Store"); return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let tr)): await apply(tr)
            case .success(.unverified): message = t("かくにん できませんでした", "Couldn't verify the purchase")
            case .pending: message = t("しょうにん まち です", "Waiting for approval")
            case .userCancelled: break
            @unknown default: message = t("かくにん できませんでした", "Couldn't verify the purchase")
            }
        } catch { message = t("こうにゅう できませんでした", "Purchase failed") }
    }

    func restore(_ t: GameText) async {
        guard !busy, !testing else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            try await AppStore.sync()
            await refresh()
            message = unlocked ? t("ふっかつ しました", "Restored") : t("こうにゅう きろくが ありません", "No purchase found")
        } catch { message = t("ふっかつ できませんでした", "Restore failed") }
    }

    private func apply(_ t: StoreKit.Transaction) async {
        guard t.productID == Self.productID, t.productType == .nonConsumable else { return }
        revision += 1
        unlocked = t.revocationDate == nil && !t.isUpgraded
        await t.finish()
    }
}

struct ParentGate: View {
    let t: GameText
    let passed: () -> Void
    @State private var a = Int.random(in: 12...19)
    @State private var b = Int.random(in: 13...19)
    @State private var answer = ""
    @State private var wrong = false

    var body: some View {
        VStack(spacing: 16) {
            Text(t("おうちの人に きいてね", "Ask a grown-up")).font(.title2.bold())
            Text(t("おうちの人へ：こたえを いれてください", "For grown-ups: enter the answer")).font(.subheadline)
            Text("\(a) + \(b) = ?").font(.system(size: 34, weight: .bold, design: .rounded))
            TextField("", text: $answer).keyboardType(.numberPad).multilineTextAlignment(.center)
                .font(.title2).padding(10).background(.white, in: RoundedRectangle(cornerRadius: 12))
                .frame(maxWidth: 160)
                .accessibilityIdentifier("game.gate.answer")
            if wrong { Text(t("ちがいます", "Not quite")).foregroundStyle(.red) }
            BigButton(title: t("つぎへ", "Continue")) {
                if Int(answer) == a + b { passed() } else {
                    wrong = true; answer = ""; a = Int.random(in: 12...19); b = Int.random(in: 13...19)
                }
            }
            .accessibilityIdentifier("game.gate.ok")
        }
        .padding(24)
    }
}

struct UnlockSheet: View {
    @ObservedObject var purchase: GamePurchase
    let t: GameText
    @State private var gatePassed = false

    var body: some View {
        if !gatePassed {
            ParentGate(t: t) { gatePassed = true }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                Text(t("ぜんぶの 島を ひらく", "Unlock every island")).font(.title2.bold())
                ForEach([
                    t("のこり 4つの 島（数字・記号・長文…）", "4 more islands (numbers, symbols, sentences…)"),
                    t("あいぼう 4ひき ぜんぶ", "All 4 partners"),
                    t("ゆびの ヒートマップと ぜんぶの きろく", "Finger heat map and full history"),
                    t("1回の かいきり・サブスクなし・こうこくなし", "One-time purchase. No subscription, no ads.")
                ], id: \.self) { line in
                    Label(line, systemImage: "checkmark.circle.fill").foregroundStyle(GameArt.olive)
                }
                BigButton(title: purchase.product.map { t("\($0.displayPrice) で ひらく", "Unlock for \($0.displayPrice)") }
                          ?? t("ひらく", "Unlock")) {
                    Task { await purchase.buy(t) }
                }
                .disabled(purchase.busy)
                .accessibilityIdentifier("game.buy")
                Button(t("こうにゅうを ふっかつ", "Restore purchase")) { Task { await purchase.restore(t) } }
                    .frame(maxWidth: .infinity)
                if let m = purchase.message { Text(m).font(.footnote).frame(maxWidth: .infinity) }
                Text(t("むりょうでも 2つの 島・ワーク・シェアは ずっと つかえます", "Free forever: 2 islands, worksheets and sharing."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(24)
            .task { await purchase.loadProduct() }
        }
    }
}
