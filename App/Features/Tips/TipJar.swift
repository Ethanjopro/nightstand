import Foundation
import Observation
import StoreKit

/// Optional tips (D-27): three consumables that unlock nothing, so the game stays the same for
/// everyone. Product IDs follow the bundle ID, so `BUNDLE_ID_PREFIX` keeps working.
@MainActor
@Observable
final class TipJar {
    enum Status: Equatable {
        case loading, ready, unavailable, purchasing, thanked, failed
    }

    private(set) var tips: [Product] = []
    private(set) var status = Status.loading

    nonisolated static var productIDs: [String] {
        let prefix = Bundle.main.bundleIdentifier ?? "com.ethanjones.nightstand"
        return ["small", "medium", "large"].map { "\(prefix).tip.\($0)" }
    }

    func load() async {
        guard tips.isEmpty else { return }
        let products = (try? await Product.products(for: Self.productIDs)) ?? []
        tips = products.sorted { $0.price < $1.price }
        status = tips.isEmpty ? .unavailable : .ready
    }

    func buy(_ tip: Product) async {
        status = .purchasing
        do {
            switch try await tip.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                status = .thanked
            case .success(.unverified(let transaction, _)):
                // Apple took the payment but the receipt didn't verify: finish it anyway, so it
                // isn't offered again, and thank them all the same.
                await transaction.finish()
                status = .thanked
            case .userCancelled, .pending:
                status = .ready
            @unknown default:
                status = .ready
            }
        } catch {
            status = .failed
        }
    }

    /// Finishes transactions that complete outside the sheet (Ask to Buy, an interrupted purchase).
    /// Started once at launch and kept for the life of the app.
    static func finishTransactionsAsTheyArrive() -> Task<Void, Never> {
        Task.detached {
            for await update in Transaction.updates {
                switch update {
                case .verified(let transaction), .unverified(let transaction, _):
                    await transaction.finish()
                }
            }
        }
    }
}
