import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

// The Live Activity's views, compiled into both the widget extension and the app so the debug
// gallery shows exactly what the system shows. The `ActivityConfiguration` that hosts them is in
// Widgets/NightLiveActivity.swift.
//
// The art (NightSceneView, LighthouseGlyph) belongs to the art pass. These views are the *frame*:
// size, margins, regions, accessibility, and what happens when the lamp goes dark.

extension NightActivityAttributes {
    /// The ship's voyage, lighting to arrival. Clamped, because `ClosedRange` traps when inverted
    /// and a final update can carry a `voyageEnd` earlier than `litAt` (the night ended early).
    /// At least a second long, since `ProgressView(timerInterval:)` needs a non-empty range
    /// (`TimerWipe` does the same).
    func voyage(for state: ContentState) -> ClosedRange<Date> {
        litAt...max(state.voyageEnd, litAt.addingTimeInterval(1))
    }

    /// The painting for a given lamp. `clock` and `caption` default to the full Lock Screen scene.
    /// With the ship's name, "Lamp lit 8h 40m" gives way to "The Marigold reached port" by timer
    /// when she docks, so the first glance at wake-up carries the good news even if the app
    /// hasn't run to end the activity.
    func scene(for state: ContentState, lamp: LampLevel, clock: SceneClock = .live,
               caption: SceneCaption? = nil, showsCaption: Bool = true) -> NightSceneConfiguration {
        NightSceneConfiguration(world: world, lamp: lamp, voyage: voyage(for: state), wake: window.end,
                                clock: clock, caption: showsCaption ? (caption ?? .litSince(litAt)) : nil,
                                rendering: .still, shipName: shipName)
    }
}

// MARK: - Lock Screen and StandBy

/// The night painting with the time built in. This is what StandBy shows (scaled 2x, full screen)
/// after a tap, and what sits on the Lock Screen.
///
/// Frame: 160 pt tall in all (taller truncates), a 14 pt margin on every side, black behind.
/// The painting is clipped to a rounded shape so its edges become a deliberate border; the
/// brief warns that art running to a Live Activity's edge gets cut off when StandBy scales it.
struct NightActivityLockScreenView: View {
    var attributes: NightActivityAttributes
    var state: NightActivityAttributes.ContentState

    /// True in StandBy's full-screen presentation (a tap on the minimal view).
    @Environment(\.isActivityFullscreen) private var isFullscreen

    var body: some View {
        painting
            .clipShape(RoundedRectangle(cornerRadius: SurfaceStyle.LiveActivity.cornerRadius(fullscreen: isFullscreen),
                                        style: .continuous))
            .padding(SurfaceStyle.LiveActivity.margin)
            .frame(maxWidth: .infinity)
            .frame(height: SurfaceStyle.LiveActivity.height)
            .background(Color.black)
            // One calm sentence instead of a swarm of timer fragments.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(NightActivitySpeech.summary(attributes: attributes, state: state))
    }

    @ViewBuilder private var painting: some View {
        let lamp = state.lamp.resting
        if lamp == .dark, let relit = state.darkUntil, relit > attributes.litAt {
            // The lamp is out until the keeper relights it. Nothing runs overnight to tell the
            // activity when that happens, so both scenes are drawn and the dark one disappears
            // at `darkUntil` by timer (DECISIONS D-02), leaving the dim lamp underneath.
            ZStack {
                NightSceneView(attributes.scene(for: state, lamp: .dim))
                NightSceneView(attributes.scene(for: state, lamp: .dark)).disappears(at: relit)
            }
        } else {
            NightSceneView(attributes.scene(for: state, lamp: lamp))
        }
    }
}

// MARK: - Dynamic Island

/// A lamp mark sized for the Island's small slots. Gold, because it is light.
private struct IslandGlyph: View {
    var lamp: LampLevel
    var size: CGFloat

    var body: some View {
        LighthouseGlyph(lamp: lamp.resting)
            .font(.system(size: size * 0.8))
            .foregroundStyle(SurfaceStyle.lamp)
            .frame(width: size, height: size)
            .widgetAccentable()
    }
}

/// StandBy's first presentation and the Dynamic Island's minimal view.
///
/// StandBy shows this *before* the full scene, so it has to look intended, not like a leftover:
/// the lamp inside a thin ring that fills as the ship nears port (Flighty's lesson: one simple
/// circular progress element, and a state that doesn't depend on live updates). The ring is the
/// system's own timer `ProgressView`, so it keeps moving with the app asleep.
struct NightActivityMinimalView: View {
    var attributes: NightActivityAttributes?
    var state: NightActivityAttributes.ContentState

    /// Lamp only. Used where the activity's attributes aren't at hand.
    init(state: NightActivityAttributes.ContentState) {
        self.attributes = nil
        self.state = state
    }

    init(attributes: NightActivityAttributes, state: NightActivityAttributes.ContentState) {
        self.attributes = attributes
        self.state = state
    }

    var body: some View {
        if let attributes {
            ProgressView(timerInterval: attributes.voyage(for: state), countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                IslandGlyph(lamp: state.lamp, size: 20)
            }
            .progressViewStyle(.circular)
            .tint(SurfaceStyle.lamp)
        } else {
            IslandGlyph(lamp: state.lamp, size: 22)
        }
    }
}

struct NightActivityCompactLeadingView: View {
    var state: NightActivityAttributes.ContentState
    var body: some View { IslandGlyph(lamp: state.lamp, size: 22) }
}

struct NightActivityCompactTrailingView: View {
    var attributes: NightActivityAttributes
    var state: NightActivityAttributes.ContentState

    var body: some View {
        SceneClockText(.live)
            .font(SurfaceStyle.label(15, weight: .semibold))
            .foregroundStyle(SurfaceStyle.moonlight)
            .minimumScaleFactor(0.8)
            .lineLimit(1)
            .widgetAccentable()
    }
}

/// Expanded, left of the camera: the lamp and the ship's name.
struct NightActivityExpandedLeadingView: View {
    var attributes: NightActivityAttributes
    var state: NightActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            IslandGlyph(lamp: state.lamp, size: 28)
            Text(attributes.shipName)
                .font(SurfaceStyle.label(13))
                .foregroundStyle(SurfaceStyle.mist)
                .lineLimit(1)
        }
    }
}

/// Expanded, right of the camera: the time.
struct NightActivityExpandedTrailingView: View {
    var attributes: NightActivityAttributes
    var state: NightActivityAttributes.ContentState

    var body: some View {
        SceneClockText(.live)
            .font(SurfaceStyle.clock(30))
            .foregroundStyle(SurfaceStyle.moonlight)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .widgetAccentable()
    }
}

/// Expanded, below: a small piece of the painting beside "Lamp lit 3h 12m" and when the ship is due.
struct NightActivityExpandedBottomView: View {
    var attributes: NightActivityAttributes
    var state: NightActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            // The Lock Screen painting's shape (374 x 160), scaled down. No clock or caption of its own.
            NightSceneView(attributes.scene(for: state, lamp: state.lamp.resting, clock: .hidden, showsCaption: false))
                .frame(width: 112, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                LampLitText(litAt: attributes.litAt)
                    .font(SurfaceStyle.label(16, weight: .semibold))
                    .foregroundStyle(SurfaceStyle.moonlight)
                    .widgetAccentable()
                Text("In port by \(state.voyageEnd, format: .dateTime.hour().minute())")
                    .font(SurfaceStyle.label(13))
                    .foregroundStyle(SurfaceStyle.mist)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

/// The expanded Dynamic Island as one view, for the debug gallery. The Live Activity itself
/// hands the three parts to the Island's `leading`, `trailing` and `bottom` regions, which sit
/// around the camera cut-out.
struct NightActivityExpandedView: View {
    var attributes: NightActivityAttributes
    var state: NightActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                NightActivityExpandedLeadingView(attributes: attributes, state: state)
                Spacer(minLength: 0)
                NightActivityExpandedTrailingView(attributes: attributes, state: state)
            }
            NightActivityExpandedBottomView(attributes: attributes, state: state)
        }
        .padding(.horizontal, 4)
    }
}

/// What VoiceOver reads for the night. A Live Activity's label is archived as a plain string and
/// can't change on its own at the arrival time, so it is worded to stay true before and after it.
enum NightActivitySpeech {
    static func summary(attributes: NightActivityAttributes, state: NightActivityAttributes.ContentState) -> String {
        let lamp: String = switch state.lamp {
        case .steady, .flicker: "The lamp is lit"
        case .dim: "The lamp burns low"
        case .dark: "The lamp is resting"
        }
        let due = state.voyageEnd.formatted(date: .omitted, time: .shortened)
        return "Nightstand. \(lamp) for the \(attributes.shipName), due in port by \(due)."
    }
}
