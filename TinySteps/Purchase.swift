import StoreKit
import SwiftUI

enum UnlockStatus: Int, Equatable {
    case absent, unverified, revoked, valid

    mutating func include(_ other: UnlockStatus) {
        if other.rawValue > rawValue { self = other }
    }

    func resolving(revocation: Bool) -> UnlockStatus {
        revocation && self == .absent ? .revoked : self
    }
}

extension StepsStore {
    static let unlockID = "com.hgsldswk.tinysteps.unlock"

    private func applyUnlock(_ result: UnlockStatus) {
        guard !isDemo else { return }
        receiptEpoch += 1
        guard result != .unverified else {
            purchaseNote = tr("暂时无法验证购买，请稍后重试。")
            return
        }
        if result == .revoked { purchaseNote = tr("这笔购买已撤销。") }
        let verified = result == .valid
        if verified { purchaseNote = nil }
        guard pro != verified || Access.pro != verified else { return }
        Access.defaults?.set(verified, forKey: "verifiedUnlock")
        pro = verified
        sync()
    }

    func listen() async {
        guard !isDemo else { return }
        for await result in StoreKit.Transaction.updates {
            guard !Task.isCancelled else { return }
            switch result {
            case .verified(let receipt):
                guard receipt.productID == Self.unlockID, receipt.productType == .nonConsumable else { continue }
                await accept(receipt)
            case .unverified(let receipt, _):
                if receipt.productID == Self.unlockID { applyUnlock(.unverified) }
            }
        }
    }

    private func accept(_ receipt: StoreKit.Transaction) async {
        if receipt.revocationDate == nil {
            applyUnlock(.valid)
        } else {
            _ = await checkReceipts(revocation: true)
        }
        await receipt.finish()
    }

    private func checkReceipts(revocation: Bool = false) async -> UnlockStatus? {
        guard !isDemo else { return nil }
        receiptEpoch += 1
        let epoch = receiptEpoch
        var status = UnlockStatus.absent
        for await result in StoreKit.Transaction.currentEntitlements {
            switch result {
            case .verified(let receipt):
                guard receipt.productID == Self.unlockID, receipt.productType == .nonConsumable else { continue }
                status.include(receipt.revocationDate == nil ? .valid : .revoked)
            case .unverified(let receipt, _):
                if receipt.productID == Self.unlockID { status.include(.unverified) }
            }
        }
        guard epoch == receiptEpoch, !Task.isCancelled else { return nil }
        status = status.resolving(revocation: revocation)
        applyUnlock(status)
        return status
    }

    func refreshPurchase() async {
        _ = await checkReceipts()
    }

    fileprivate func loadPrice() async {
        guard !isDemo, product == nil, !pro else { return }
        let products = try? await Product.products(for: [Self.unlockID])
        guard !Task.isCancelled else { return }
        product = products?.first { $0.id == Self.unlockID && $0.type == .nonConsumable }
        if product == nil && purchaseNote == nil {
            purchaseNote = tr("暂时无法读取价格，请稍后重试。")
        } else if product != nil && purchaseNote == tr("暂时无法读取价格，请稍后重试。") {
            purchaseNote = nil
        }
    }

    func buy(restore: Bool) async {
        guard !buying, !isDemo, restore || !pro else { return }
        buying = true
        purchaseNote = nil
        defer { buying = false }
        do {
            if restore {
                try await AppStore.sync()
                guard let result = await checkReceipts() else { return }
                switch result {
                case .valid: purchaseNote = tr("购买已恢复")
                case .absent: purchaseNote = tr("没有找到可恢复的购买。")
                case .revoked, .unverified: break
                }
                return
            }
            guard let product else {
                await loadPrice()
                return
            }
            switch try await product.purchase() {
            case .success(.verified(let receipt)):
                guard receipt.productID == Self.unlockID, receipt.productType == .nonConsumable else {
                    applyUnlock(.unverified)
                    return
                }
                await accept(receipt)
            case .success(.unverified(_, _)):
                applyUnlock(.unverified)
            case .pending:
                if !pro { purchaseNote = tr("正在等待购买批准。") }
            case .userCancelled: break
            @unknown default:
                purchaseNote = tr("无法完成购买或恢复，请稍后重试。")
            }
        } catch StoreKitError.userCancelled {
            return
        } catch {
            purchaseNote = tr("无法完成购买或恢复，请稍后重试。")
        }
    }
}

struct PaywallView: View {
    @EnvironmentObject private var store: StepsStore

    private var action: String {
        if store.isDemo { return fmt("永久解锁 · %@", "US$3.99") }
        if let price = store.product?.displayPrice { return fmt("永久解锁 · %@", price) }
        return tr("查看价格")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(tr("一小步") + " · " + tr("高级版"), systemImage: "leaf.fill")
                    .font(.headline).foregroundStyle(store.accent)
                Spacer()
                Button(action: close) { RoundIcon("xmark", tr("关闭")) }
                    .foregroundStyle(Palette.ink)
                    .accessibilityIdentifier("closePaywall")
            }
            .frame(maxWidth: 520).padding(.horizontal, 20).padding(.top, 6)
            ScrollView {
                VStack(spacing: 15) {
                    VStack(spacing: 4) {
                        CairnView(count: 4, animate: false).frame(height: 132)
                        Text(tr("给小石子更多空间"))
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .multilineTextAlignment(.center)
                        Text(tr("一次买断，无订阅")).font(.subheadline).foregroundStyle(Palette.soft)
                    }
                    VStack(alignment: .leading, spacing: 13) {
                        benefit("infinity", tr("同时进行的事、流程和自建模板不限数量"))
                        benefit("square.and.arrow.up", tr("导出模板，和家人一起用"))
                        benefit("rectangle.split.2x1", tr("中号步骤组件和石庭组件"))
                        benefit("tree.fill", tr("收集全部景物，换上喜欢的主题色"))
                        benefit("calendar", tr("把每月回顾做成分享图"))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .paperCard()
                    Text(tr("免费版可同时进行 2 件事，保存 3 个流程和 5 个自建模板。已有内容可以继续用。"))
                        .font(.footnote).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
                    controls
                }
                .pageWidth(520)
            }
        }
        .foregroundStyle(Palette.ink)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .marker("paywall-screen")
        .task { await store.loadPrice() }
        .onChange(of: store.pro, initial: true) { _, unlocked in
            if unlocked { close() }
        }
    }

    private var controls: some View {
        VStack(spacing: 7) {
            Button {
                Task { await store.buy(restore: false) }
            } label: {
                if store.buying { ProgressView() } else { Text(action) }
            }
            .buttonStyle(MainAction()).accessibilityIdentifier("unlock")
            Button {
                Task { await store.buy(restore: true) }
            } label: {
                Text(tr("恢复购买")).font(.subheadline.bold()).foregroundStyle(store.accent)
                    .frame(minWidth: 88, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("restore")
            if let note = store.purchaseNote {
                Text(note).font(.footnote).foregroundStyle(Palette.soft)
                    .multilineTextAlignment(.center).accessibilityIdentifier("purchaseNote")
            }
        }
        .disabled(store.buying)
    }

    private func close() {
        if store.path.last == .premium { store.path.removeLast() }
    }

    private func benefit(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).font(.body.weight(.semibold))
                .foregroundStyle(store.accent).frame(width: 26).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
