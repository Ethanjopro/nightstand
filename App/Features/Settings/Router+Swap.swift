import Foundation

extension Router {
    /// Replaces the open sheet with another one.
    ///
    /// Assigning a new item to a `.sheet(item:)` that is already showing is unreliable in SwiftUI (the
    /// old sheet can dismiss without the new one appearing), so close first and open once the dismissal
    /// has finished. Debug → gallery and Settings → debug both go through here.
    func swap(to next: AppSheet) {
        sheet = nil
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            self?.sheet = next
        }
    }
}
