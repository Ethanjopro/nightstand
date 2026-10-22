import SwiftUI

/// Tokens for the experience screens (home, night, morning, world). Shared chrome tokens stay in
/// `DesignSystem.swift`; these are nested so they can't collide with other features' additions.
/// Values come from docs/research/design-brief.md §2 (sunrise palette, accents) and §5 (motion).
extension DS {
    enum Home {
        /// Darkens the top and bottom of the diorama just enough for white text, whatever the sky.
        static let topScrim = SwiftUI.Color.black.opacity(0.42)
        static let bottomScrim = SwiftUI.Color.black.opacity(0.5)
        /// A soft shadow under text that sits directly on the painting.
        static let textShadow = SwiftUI.Color.black.opacity(0.28)

        /// The press-and-hold that lights the lamp (brief §5, after (Not Boring) Habits).
        static let holdDuration: Double = 0.9
        static let lampControlSize: CGFloat = 96

        /// The ignition ceremony: lamp fades up 1.2 s easeOut, one beam sweep of 2 s,
        /// then the screen goes to black at the 3 s mark and the night begins.
        static let lampFadeUp: Double = 1.2
        static let beamDelay: Double = 0.35
        static let beamSweep: Double = 2.0
        static let blackoutDuration: Double = 0.65
        static var ceremonyLength: Double { beamDelay + beamSweep + blackoutDuration }
    }

    enum Night {
        /// The faint controls a tap reveals.
        static let controlInk = SwiftUI.Color.white.opacity(0.62)
        static let controlHairline = SwiftUI.Color.white.opacity(0.22)
        static let controlsLinger: Double = 4
        /// How often the night checks whether morning has come.
        static let refreshInterval: Double = 15
    }

    enum Morning {
        static let paper = DS.Color.cream
        static let ink = DS.Color.ink
        static let inkSecondary = DS.Color.ink.opacity(0.66)
        static let hairline = DS.Color.ink.opacity(0.12)
        /// The only cool note in the palette; marks something newly built.
        static let sage = SwiftUI.Color(red: 0.561, green: 0.663, blue: 0.545)          // #8FA98B
        /// Pre-dawn, behind the scene while it loads and under Reduce Motion's cross-fade.
        static let predawn = SwiftUI.Color(red: 0.549, green: 0.416, blue: 0.525)       // #8C6A86
        static let cardRadius: CGFloat = 30

        /// The reveal (brief §5): 3.5 s for the scene, then the card after a 0.4 s pause,
        /// its lines 0.25 s apart.
        static let revealDuration: Double = 3.5
        static let cardDelay: Double = 0.4
        static let lineStagger: Double = 0.25
        /// Critically damped: the card and the new piece settle without overshoot.
        static let settle = Animation.spring(response: 0.6, dampingFraction: 1.0)
    }
}
