import SwiftUI

public extension View {
    /// Approximates StandBy night mode (dark room): luminance mapped to deep red on black.
    /// The debug gallery uses this to check every night view reads in red monochrome.
    func standByNightMode(_ enabled: Bool = true) -> some View {
        Group {
            if enabled {
                self
                    .grayscale(1)
                    .colorMultiply(Color(red: 1, green: 0.13, blue: 0.08))
                    .background(Color.black)
            } else {
                self
            }
        }
    }
}
