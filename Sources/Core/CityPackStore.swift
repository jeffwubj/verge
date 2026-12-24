import Foundation
import Observation
import StoreKit

/// The only in-app purchase: one non-consumable that unlocks every paid city.
public enum CityPack {
    public static let productID = "net.hyperpurity.offtheclock.cities.pack"
}

/// Whether the city pack is owned, readable from anywhere on the main thread, including the
/// scene and the saved-city lookup. `CityPackStore` is the only writer; it recomputes the value
/// from StoreKit's signed entitlements and never persists it, so a refund locks the cities again.
public enum CityAccess {
    /// Written only by `CityPackStore` on the main thread.
    public nonisolated(unsafe) static var ownsCityPack = false

    static func setOwnsCityPack(_ owns: Bool) {
        ownsCityPack = owns
    }
}

/// One verified StoreKit transaction, reduced to what the unlock decision needs. Keeping this
/// free of StoreKit lets the decision be unit tested.
struct CityPackEntitlement: Equatable, Sendable {
    let productID: String
    /// Set when the purchase was refunded or revoked.
    let revocationDate: Date?
}

enum CityPackEntitlements {
    /// The pack is owned when any verified, unrevoked transaction is for the pack product.
    static func ownsPack(_ entitlements: [CityPackEntitlement]) -> Bool {
        entitlements.contains { $0.productID == CityPack.productID && $0.revocationDate == nil }
    }
}

/// Result of a purchase or restore, reduced to what the paywall needs to say.
public enum CityPackPurchaseOutcome: Equatable, Sendable {
    case unlocked
    /// Ask to Buy: a parent still has to approve.
    case pending
    case cancelled
    /// StoreKit could not verify the transaction. Nothing is unlocked.
    case unverified
    case failed
}

/// Loads the city pack product and tracks whether it is owned.
///
/// Ownership comes only from `Transaction.currentEntitlements`: on launch, after every purchase
/// or restore, and whenever `Transaction.updates` delivers a change (a refund, an approved Ask to
/// Buy, a Family Sharing change, or a purchase made on another device).
@MainActor
@Observable
public final class CityPackStore {
    public static let shared = CityPackStore()

    public private(set) var ownsCityPack = false
    /// Localized price from the App Store. Nil until the product loads; the UI never invents one.
    public private(set) var displayPrice: String?
    /// True while the product is being fetched, so the paywall can tell loading from unavailable.
    public private(set) var isLoadingProduct = false
    public private(set) var isPurchasing = false
    public private(set) var isRestoring = false

    @ObservationIgnored private var product: Product?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var storefrontTask: Task<Void, Never>?

    private init() {}

    /// Starts listening before the first scene reads the saved city, then loads the product.
    public func start() async {
        if updatesTask == nil {
            updatesTask = Task { [weak self] in
                for await update in Transaction.updates {
                    guard let self else { return }
                    // Unverified updates unlock nothing; the entitlement refresh below decides.
                    if case .verified(let transaction) = update {
                        await transaction.finish()
                    }
                    await self.refreshEntitlements()
                }
            }
        }
        if storefrontTask == nil {
            storefrontTask = Task { [weak self] in
                for await _ in Storefront.updates {
                    guard let self else { return }
                    // A different storefront means a different currency and price.
                    self.product = nil
                    self.displayPrice = nil
                    await self.loadProduct()
                }
            }
        }
        await refreshEntitlements()
        await loadProduct()
    }

    public func refreshEntitlements() async {
        var verified: [CityPackEntitlement] = []
        for await result in Transaction.currentEntitlements {
            // Unverified entitlements never count. Family Sharing purchases arrive here too.
            guard case .verified(let transaction) = result else { continue }
            verified.append(CityPackEntitlement(productID: transaction.productID, revocationDate: transaction.revocationDate))
        }
        setOwned(CityPackEntitlements.ownsPack(verified))
    }

    /// Loads the product, retrying because the request can fail or come back empty right after
    /// launch. An ID that does not match App Store Connect also comes back empty, without an error.
    public func loadProduct(attempts: Int = 3) async {
        guard product == nil, !isLoadingProduct else { return }
        isLoadingProduct = true
        defer { isLoadingProduct = false }
        for attempt in 0..<max(1, attempts) {
            if let loaded = try? await Product.products(for: [CityPack.productID]).first {
                product = loaded
                displayPrice = loaded.displayPrice
                return
            }
            if attempt < attempts - 1 {
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    public func purchase() async -> CityPackPurchaseOutcome {
        guard !isPurchasing else { return .cancelled }
        if product == nil { await loadProduct() }
        guard let product else { return .failed }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refreshEntitlements()
                return ownsCityPack ? .unlocked : .failed
            case .success(.unverified):
                return .unverified
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// Only called from the paywall's Restore button: `AppStore.sync()` can ask for the Apple
    /// Account password, so it must never run on its own at launch.
    public func restore() async -> CityPackPurchaseOutcome {
        guard !isRestoring else { return .failed }
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
        } catch {
            // Closing the sign-in sheet lands here; nothing changed, so say nothing.
            return .cancelled
        }
        await refreshEntitlements()
        return ownsCityPack ? .unlocked : .failed
    }

    private func setOwned(_ owns: Bool) {
        ownsCityPack = owns
        CityAccess.setOwnsCityPack(owns)
    }
}
