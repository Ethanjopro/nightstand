import Foundation
import Testing
@testable import Nightstand

/// The purchase flow is checked by running the Nightstand scheme from Xcode (Config/Tips.storekit is
/// attached to its run action) and in TestFlight's sandbox: in this setup `SKTestSession` never
/// takes over from the sandbox inside hosted tests (D-27).
@Suite("Tip jar")
struct TipJarTests {
    @Test func tipsFollowTheBundleID() {
        #expect(TipJar.productIDs == ["small", "medium", "large"].map { "com.ethanjones.nightstand.tip.\($0)" })
    }

    @Test func theLocalStoreSellsTheSameTips() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Config/Tips.storekit")
        let config = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let products = try #require(config?["products"] as? [[String: Any]])
        #expect(Set(products.compactMap { $0["productID"] as? String }) == Set(TipJar.productIDs))
        #expect(products.allSatisfy { $0["type"] as? String == "Consumable" }, "tips unlock nothing")
    }
}
