import StoreKit
import SwiftUI

/// «جمعيتي بلس» (StoreKit 2): monthly or yearly subscription, or a one-time lifetime unlock.
@MainActor
final class PlusStore: ObservableObject {
    enum Plan: String, CaseIterable, Identifiable {
        case monthly, yearly, lifetime
        var id: String { rawValue }
        var productID: String { "gameyati_plus_" + rawValue }

        var title: String {
            switch self {
            case .monthly: return "شهري"
            case .yearly: return "سنوي"
            case .lifetime: return "مدى الحياة"
            }
        }

        /// Billing period shown next to the price.
        var period: String {
            switch self {
            case .monthly: return "كل شهر"
            case .yearly: return "كل سنة"
            case .lifetime: return "دفعة واحدة"
            }
        }
    }

    enum Outcome { case done, cancelled, message(String) }

    @Published private(set) var active = false
    @Published private(set) var products: [Plan: Product] = [:]
    @Published private(set) var busy = false
    @Published private(set) var loadFailed = false

    private var updates: Task<Void, Never>?

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            await self?.refresh()
            await self?.loadProducts()
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
    }

    func loadProducts() async {
        guard products.count < Plan.allCases.count else { return }
        loadFailed = false
        let found = (try? await Product.products(for: Plan.allCases.map(\.productID))) ?? []
        for product in found {
            if let plan = Plan.allCases.first(where: { $0.productID == product.id }) { products[plan] = product }
        }
        loadFailed = products.isEmpty
    }

    func buy(_ plan: Plan) async -> Outcome {
        guard !busy else { return .cancelled }
        guard let product = products[plan] else { return .message("هذه الخطة غير متاحة الآن") }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
                return .done
            case .userCancelled:
                return .cancelled
            case .pending:
                return .message("الدفع قيد التأكيد، ويُفعَّل «بلس» فور اكتماله")
            default:
                return .message("لم يكتمل الشراء. حاول مرة أخرى")
            }
        } catch {
            return .message("لم يكتمل الشراء. حاول مرة أخرى")
        }
    }

    func restore() async -> String {
        busy = true
        defer { busy = false }
        let reached = (try? await AppStore.sync()) != nil
        await refresh()
        if active { return "استُرجع «بلس» على هذا الجهاز" }
        return reached ? "لا توجد مشتريات على هذا الحساب" : "تعذّر الوصول إلى مشترياتك الآن"
    }

    private func refresh() async {
        let ours = Set(Plan.allCases.map(\.productID))
        var on = false
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement,
                  ours.contains(transaction.productID), transaction.revocationDate == nil else { continue }
            if let end = transaction.expirationDate, end < Date() { continue }
            on = true
        }
        active = on
    }
}
