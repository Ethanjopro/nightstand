import SwiftUI

/// UI tokens for app chrome (scenes have their own palette in NightstandScenes).
/// Sources: docs/research/design-brief.md §2–3. Extend in your own files; keep these names stable.
enum DS {
    enum Color {
        /// Night background: pure black (OLED, StandBy).
        static let night = SwiftUI.Color.black
        /// Morning card paper and ink (12.8:1).
        static let cream = SwiftUI.Color(red: 1.0, green: 0.965, blue: 0.918)       // #FFF6EA
        static let ink = SwiftUI.Color(red: 0.247, green: 0.149, blue: 0.188)       // #3F2630
        /// Lamp gold: reserved for light (the lamp, the light-the-lamp control).
        static let lamp = SwiftUI.Color(red: 1.0, green: 0.784, blue: 0.341)        // #FFC857
        /// Text on night backgrounds.
        static let moonlight = SwiftUI.Color(red: 0.93, green: 0.90, blue: 0.86)
        static let mist = SwiftUI.Color.white.opacity(0.55)
    }

    enum Font {
        /// Story text: New York.
        static func story(_ size: CGFloat = 20, weight: SwiftUI.Font.Weight = .regular) -> SwiftUI.Font {
            .system(size: size, weight: weight, design: .serif)
        }
        /// "While you slept" and screen titles.
        static func title(_ size: CGFloat = 30) -> SwiftUI.Font { .system(size: size, weight: .semibold, design: .serif) }
        /// UI labels: SF Rounded.
        static func label(_ size: CGFloat = 15, weight: SwiftUI.Font.Weight = .medium) -> SwiftUI.Font {
            .system(size: size, weight: weight, design: .rounded)
        }
        /// Clock digits in the app.
        static func clock(_ size: CGFloat) -> SwiftUI.Font { .system(size: size, weight: .medium, design: .rounded).monospacedDigit() }
    }

    /// The largest text size the app follows (AX3). Past it these layouts break; checked at every
    /// size with scripts/showcase.sh. Sheets don't inherit it, so each sheet applies it too.
    static let largestText = DynamicTypeSize.accessibility3

    enum Motion {
        static let gentle = Animation.easeInOut(duration: 0.6)
        static let lampUp = Animation.easeOut(duration: 1.2)
        static let settle = Animation.spring(response: 0.6, dampingFraction: 1.0)
    }
}
