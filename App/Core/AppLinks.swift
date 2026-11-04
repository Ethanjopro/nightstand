import Foundation

/// The links in Settings → About. Each row appears only once its link is filled in here, so nothing
/// broken ships before the pages are hosted (PLAN.md → Stage 3).
enum AppLinks {
    /// The hosted privacy policy (draft: docs/release/privacy-policy.md). App Review requires one.
    static let privacyPolicy: URL? = nil
    /// The hosted support page (draft: docs/release/support.md).
    static let support: URL? = nil
    /// Where "Send feedback" writes to.
    static let feedbackEmail: String? = nil
    /// The numeric app ID App Store Connect assigns (the digits in the app's App Store URL).
    static let appStoreID: String? = nil

    struct Row: Hashable {
        let title: String
        let url: URL
    }

    /// The rows that can be shown, in order.
    static var aboutRows: [Row] {
        [
            appStoreID.flatMap { URL(string: "https://apps.apple.com/app/id\($0)?action=write-review") }
                .map { Row(title: "Rate Nightstand", url: $0) },
            feedbackEmail.flatMap { URL(string: "mailto:\($0)?subject=Nightstand") }
                .map { Row(title: "Send feedback", url: $0) },
            support.map { Row(title: "Help", url: $0) },
            privacyPolicy.map { Row(title: "Privacy policy", url: $0) },
        ].compactMap { $0 }
    }
}
