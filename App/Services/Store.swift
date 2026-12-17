import Foundation
import StoreKit

/// Dyme Pro (the full day review), sold as auto-renewing subscriptions with the store's own
/// introductory offer (7-day free trial). No custom trial logic: Apple decides eligibility.
///
/// Product IDs must match App Store Connect. For local testing, the Dyme scheme uses Dyme.storekit.
/// Country prices (e.g. a low Kazakhstan tier) are set per storefront in App Store Connect, not here.
@MainActor
final class Store: ObservableObject {
    static let annualID = "dyme.pro.annual"
    static let monthlyID = "dyme.pro.monthly"
    static let productIDs = [annualID, monthlyID]

    @Published private(set) var products: [Product] = []
    @Published private(set) var isPro = false
    @Published private(set) var trialEligible = false
    @Published private(set) var loading = true
    @Published var errorMessage: String?

    private var updates: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refreshEntitlements()
            }
        }
        Task { await load() }
    }

    var annual: Product? { products.first { $0.id == Self.annualID } }
    var monthly: Product? { products.first { $0.id == Self.monthlyID } }

    func load() async {
        loading = true
        defer { loading = false }
        // Entitlements first: Pro must not depend on the product fetch (slow or offline).
        await refreshEntitlements()
        do {
            products = try await Product.products(for: Self.productIDs)
            if let sub = annual?.subscription ?? monthly?.subscription {
                trialEligible = await sub.isEligibleForIntroOffer
            }
        } catch {
            errorMessage = "Couldn't load subscriptions: \(error.localizedDescription)"
        }
        await refreshEntitlements()
    }

    func refreshEntitlements() async {
        var pro = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, Self.productIDs.contains(t.productID), t.revocationDate == nil {
                pro = true
            }
        }
        #if DEBUG
        // `-debugPro YES` unlocks Pro in debug builds (screenshots, device testing without a sandbox account).
        pro = pro || UserDefaults.standard.bool(forKey: "debugPro")
        #endif
        #if DEMO_BUILD
        pro = true  // investors see every screen without a sandbox purchase
        #endif
        isPro = pro
    }

    func purchase(_ product: Product) async {
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let t) = verification { await t.finish() }
                await refreshEntitlements()
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = "Purchase failed: \(error.localizedDescription)"
        }
    }

    func restore() async {
        do { try await AppStore.sync() } catch { errorMessage = "Restore failed: \(error.localizedDescription)" }
        await refreshEntitlements()
    }

    /// "7-day free trial", if the product has a free-trial introductory offer and the user is eligible.
    func trialText(for product: Product) -> String? {
        guard trialEligible, let offer = product.subscription?.introductoryOffer, offer.paymentMode == .freeTrial
        else { return nil }
        let p = offer.period
        let days = switch p.unit {
        case .day: p.value
        case .week: p.value * 7
        case .month: p.value * 30
        case .year: p.value * 365
        @unknown default: p.value
        }
        return "\(days)-day free trial"
    }
}
