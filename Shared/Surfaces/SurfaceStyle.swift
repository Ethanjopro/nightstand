import SwiftUI
import NightstandScenes
import NightstandCore

// Design tokens for the system surfaces (Live Activity, widgets, Control).
//
// `DS` (App/Features/DesignSystem.swift) is app-only, but these views are compiled into the
// widget extension too, so the few tokens they need live here. Values match the research
// brief (docs/research/design-brief.md §2–3) and `DS` exactly; change them in both places.

enum SurfaceStyle {

    // MARK: Colour

    /// Lamp gold #FFC857. Reserved for light: the lamp, the ring around it, the light-the-lamp control.
    static let lamp = Color(red: 1.0, green: 0.784, blue: 0.341)
    /// Ink #3F2630: text on gold and on cream (12.8:1).
    static let ink = Color(red: 0.247, green: 0.149, blue: 0.188)
    /// Cream #FFF6EA: story text over a darkened picture.
    static let cream = Color(red: 1.0, green: 0.965, blue: 0.918)
    /// Warm off-white for text over night art.
    static let moonlight = Color(red: 0.93, green: 0.90, blue: 0.86)
    /// Quiet secondary text over night art.
    static let mist = Color.white.opacity(0.62)

    // MARK: Type (SF Rounded, Medium or heavier: HIG keeps Live Activities and widgets off thin weights)

    static func label(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// New York: the voice of the story lines ("Marigold reached port"), as in the morning card.
    static func story(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func clock(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .rounded).monospacedDigit()
    }

    /// The time of day, without AM/PM, the same style as the scene's clock.
    static var clockFormat: Date.VerbatimFormatStyle { SceneClockText.format }

    // MARK: Live Activity frame

    enum LiveActivity {
        /// The Lock Screen presentation is truncated above 160 pt (platform-facts Q5).
        static let height: CGFloat = 160
        /// HIG: keep a 14 pt margin around Live Activity content.
        static let margin: CGFloat = 14

        /// Corner radius for the painting, chosen to sit concentric inside the card it lives in
        /// (outer radius minus margin). The Lock Screen card is about 26 pt. In StandBy the same
        /// view fills the screen at 2×, whose corner is about 50 pt on current iPhones, which is
        /// 25 pt before scaling. Both are estimates to confirm on a device (Stage 2).
        static func cornerRadius(fullscreen: Bool) -> CGFloat { fullscreen ? 11 : 12 }
    }
}

// MARK: - Lamp

extension LampLevel {
    /// The lamp as a *still* surface should draw it. A flicker lasts ten minutes, and a Live
    /// Activity has no way to hear that it ended (the app is asleep), so a frozen "flicker"
    /// would misreport the lamp all night. The lamp steadied; show it steady.
    var resting: LampLevel { self == .flicker ? .steady : self }
}
