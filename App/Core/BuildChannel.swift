import Foundation
import StoreKit

/// Where this copy of the app came from. The debug tools (fast-forward nights, the simulated
/// detector, reset) are for Xcode and TestFlight builds; App Store players never see them (D-25).
enum BuildChannel: String, Sendable {
    case xcode, testFlight, appStore

    /// Unknown counts as the App Store: hidden is the safe side.
    var allowsDebugTools: Bool { self != .appStore }

    /// A one-word file in the app's own Application Support (not UserDefaults: the app uses no
    /// required-reason APIs, see PrivacyInfo.xcprivacy).
    private static var cacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("build-channel.txt")
    }

    /// The channel last read from StoreKit, so launch doesn't wait for it. The App Store until one
    /// has been read.
    static var cached: BuildChannel {
        #if DEBUG || targetEnvironment(simulator)
        return .xcode
        #else
        return (try? String(contentsOf: cacheURL, encoding: .utf8)).flatMap(BuildChannel.init(rawValue:)) ?? .appStore
        #endif
    }

    /// Asks StoreKit which environment signed this copy. nil when it can't say (offline on a first
    /// launch, or a transaction that doesn't verify): the caller keeps what it has.
    static func resolve() async -> BuildChannel? {
        #if DEBUG || targetEnvironment(simulator)
        return .xcode
        #else
        guard case .verified(let transaction)? = try? await AppTransaction.shared else { return nil }
        let channel: BuildChannel = switch transaction.environment {
        case .xcode: .xcode
        case .sandbox: .testFlight
        default: .appStore
        }
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? channel.rawValue.write(to: cacheURL, atomically: true, encoding: .utf8)
        return channel
        #endif
    }
}
