import AppIntents
import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

// Small, reusable parts of the widgets. Compiled into the widget extension and the app (the debug
// gallery draws the same views the system does).

// MARK: - The picture behind a widget

extension LighthouseEntry {
    /// The night painting for a night in progress, drawn as a still: motion comes from the system's
    /// own timers, so it keeps going between timeline entries.
    func nightScene(_ night: LighthouseMoment.Night, clock: SceneClock = .live) -> NightSceneConfiguration {
        let litAt = night.night.litAt
        return NightSceneConfiguration(world: world, lamp: night.lamp, voyage: litAt...max(litAt, night.voyageEnd),
                                       wake: night.night.window.end, clock: clock, caption: .litSince(litAt), rendering: .still)
    }
}

/// What fills a widget: the night painting while the lamp burns, the sunrise once it's morning,
/// otherwise the world at the sky's time of day. Always full-bleed; the caller adds text over it.
struct WidgetBackdrop: View {
    var entry: LighthouseEntry

    var body: some View {
        switch entry.moment {
        case .night(let night):
            NightSceneView(entry.nightScene(night))
        case .morning(let morning):
            MorningSceneView(MorningSceneConfiguration(world: entry.world, outcome: morning.outcome,
                                                       shipName: morning.shipName, reveal: 1, rendering: .still))
        case .welcome, .ready, .resting:
            WorldDioramaView(DioramaConfiguration(world: entry.world, sky: entry.sky, lamp: nil, rendering: .still))
        }
    }
}

// MARK: - Text over pictures

/// A fade to black along the bottom edge so text stays readable over any sky.
/// (Contrast over the dusky top band of the sunrise palette is only 4.3:1 for cream: brief §2b.)
struct BottomScrim: View {
    var strength: Double = 0.66

    var body: some View {
        LinearGradient(colors: [.black.opacity(0), .black.opacity(strength)], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// "3 nights", small, over the picture. Omitted entirely when there is no run to show.
struct StreakChip: View {
    var text: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "moon.stars.fill").font(.system(size: 10, weight: .semibold))
            Text(text)
        }
        .font(SurfaceStyle.label(12, weight: .semibold))
        .foregroundStyle(SurfaceStyle.moonlight)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.4)))
    }
}

/// A two-line caption: a lead and an optional quieter line under it.
struct WidgetCaption: View {
    var lead: String
    var detail: String?
    /// The lead in New York (a line of the story) rather than SF Rounded (a label).
    var storyVoice = false
    var leadSize: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(lead)
                .font(storyVoice ? SurfaceStyle.story(leadSize) : SurfaceStyle.label(leadSize, weight: .semibold))
                .foregroundStyle(storyVoice ? SurfaceStyle.cream : SurfaceStyle.moonlight)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            if let detail {
                Text(detail)
                    .font(SurfaceStyle.label(12))
                    .foregroundStyle(SurfaceStyle.mist)
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

// MARK: - The button

/// "Light the lamp", right on the widget. The same intent as the app's button, the Control and
/// Shortcuts. Gold only in full colour; on a tinted Home Screen or the Lock Screen it becomes an
/// outline in the system's own tint, since gold would be flattened there.
struct LightLampButton: View {
    var showsIcon = true
    /// Stretch across the available width (the small widget).
    var fillsWidth = false

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Button(intent: LightTheLampIntent()) {
            HStack(spacing: 6) {
                if showsIcon {
                    // The game's own mark, not a stock symbol. It takes the button's ink (or tint) as it is.
                    LighthouseGlyph(lamp: .steady)
                        .frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                }
                Text("Light the lamp")
            }
            .font(SurfaceStyle.label(14, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(renderingMode == .fullColor ? AnyShapeStyle(SurfaceStyle.ink) : AnyShapeStyle(.primary))
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background {
                if renderingMode == .fullColor {
                    Capsule().fill(SurfaceStyle.lamp)
                } else {
                    Capsule().strokeBorder(lineWidth: 1.5)
                }
            }
            .widgetAccentable()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The ship

/// The ship's progress to port as a thin gold line the system fills by itself.
struct VoyageBar: View {
    var range: ClosedRange<Date>

    init(litAt: Date, arrival: Date) {
        // `ProgressView(timerInterval:)` needs a non-empty range.
        self.range = litAt...max(arrival, litAt.addingTimeInterval(1))
    }

    var body: some View {
        ProgressView(timerInterval: range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            .progressViewStyle(.linear)
            .tint(SurfaceStyle.lamp)
            .accessibilityHidden(true)
    }
}

extension LampLevel {
    /// Three gentle words for the lamp, for the one place a widget names it.
    var phrase: String {
        switch self {
        case .steady: "Lamp steady"
        case .flicker: "Lamp flickering"
        case .dim: "Lamp burning low"
        case .dark: "Lamp out for a while"
        }
    }
}
