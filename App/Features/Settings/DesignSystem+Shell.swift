import SwiftUI
import NightstandCore

/// Tokens and small components shared by the shell screens (onboarding, settings, log, debug).
/// Kept in a `Shell` namespace so it can never collide with another pass's `DesignSystem+…` file.
///
/// Why text styles rather than `DS.Font`'s fixed sizes: design brief §3 asks for Dynamic Type,
/// and settings / onboarding are the screens most likely to be read at a larger size.
extension DS {
    enum Shell {

        // MARK: Colour

        /// Settings, log and debug background: black with a trace of violet, so it reads as a dark
        /// room rather than a void. Pure black is kept for the night scene itself (DS.Color.night).
        static let paper = SwiftUI.Color(red: 0.047, green: 0.043, blue: 0.063)        // #0C0B10
        /// A raised card on `paper`.
        static let card = SwiftUI.Color.white.opacity(0.065)
        static let hairline = SwiftUI.Color.white.opacity(0.10)
        /// Controls (toggles, pickers) take the brief's one cool note, sage, because lamp gold is
        /// reserved for light (design brief §2c). Sage on `paper` is 7.2:1.
        static let sage = SwiftUI.Color(red: 0.561, green: 0.663, blue: 0.545)          // #8FA98B
        /// Secondary text on dark: moonlight at 62% (6.4:1 on `paper`).
        static let secondary = DS.Color.moonlight.opacity(0.62)

        // MARK: Type (text styles, so Dynamic Type works)

        /// SF Rounded for UI labels.
        static func ui(_ style: SwiftUI.Font.TextStyle = .body, weight: SwiftUI.Font.Weight = .medium) -> SwiftUI.Font {
            .system(style, design: .rounded, weight: weight)
        }

        /// New York for titles and anything read like a page of a book.
        static func serif(_ style: SwiftUI.Font.TextStyle = .title2, weight: SwiftUI.Font.Weight = .semibold) -> SwiftUI.Font {
            .system(style, design: .serif, weight: weight)
        }

        /// SF Mono, debug menu only (design brief §3).
        static func mono(_ style: SwiftUI.Font.TextStyle = .footnote, weight: SwiftUI.Font.Weight = .regular) -> SwiftUI.Font {
            .system(style, design: .monospaced, weight: weight)
        }
    }
}

// MARK: - Components

/// The lamp as a dot: gold glow for a steady lamp, fading as it flickers and dims, a hollow ring when
/// it is out. Used wherever a screen needs to say "how the lamp did" without words.
struct ShellLampDot: View {
    var level: LampLevel
    var size: CGFloat = 18

    var body: some View {
        ZStack {
            if level == .dark {
                Circle().strokeBorder(DS.Color.lamp.opacity(0.5), lineWidth: max(1.5, size / 11))
            } else {
                Circle()
                    .fill(DS.Color.lamp.opacity(0.35 + 0.65 * level.brightness))
                    .shadow(color: DS.Color.lamp.opacity(0.55 * level.brightness), radius: size / 2.2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Primary and secondary pill buttons for the shell screens. Primary is a pale moonlight pill with ink
/// text (never gold: gold means light).
struct ShellPillButtonStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Shell.ui(.headline, weight: .semibold))
            .foregroundStyle(prominent ? DS.Color.ink : DS.Color.moonlight)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Capsule().fill(prominent ? DS.Color.moonlight : DS.Shell.card))
            .overlay(Capsule().strokeBorder(prominent ? .clear : DS.Shell.hairline))
            .opacity(isEnabled ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// A quiet text-only button ("Back", "Not now").
struct ShellQuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Shell.ui(.subheadline))
            .foregroundStyle(DS.Shell.secondary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
