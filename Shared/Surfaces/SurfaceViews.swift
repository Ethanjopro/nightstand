import AppIntents
import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

// Widget views, compiled into both the widget extension and the app so the app's debug gallery
// renders exactly what the system shows. The Widget wrappers live in Widgets/. The Live Activity
// views are in ActivityViews.swift; the small parts they share with these are in WidgetPieces.swift.
//
// One idea runs through every size: the widget is a window onto the lighthouse, and the only
// thing it ever asks is "light the lamp". Before bedtime that is a gold button over the world;
// at night the window shows the night painting and asks nothing; in the morning it says where the ship is.

struct LighthouseWidgetView: View {
    var entry: LighthouseEntry
    var family: WidgetFamily

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if let spoken = entry.spokenSummary {
            // One calm sentence instead of a pile of timer fragments. (Not when there's a button to find.)
            content.widgetURL(entry.link)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        } else {
            content.widgetURL(entry.link)
        }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular: AccessoryCircularBody(entry: entry)
        case .accessoryRectangular: AccessoryRectangularBody(entry: entry)
        case .accessoryInline: AccessoryInlineBody(entry: entry)
        default:
            // A tinted Home Screen flattens colour to one accent and white, which would turn a full-bleed
            // painting into a slab. There, show the mark and the words instead. Everywhere else (full colour,
            // and StandBy's red night mode, which maps luminance and so suits the night art) show the painting.
            if renderingMode == .accented {
                TintedBody(entry: entry, family: family)
            } else {
                switch family {
                case .systemMedium: MediumBody(entry: entry)
                case .systemLarge, .systemExtraLarge: LargeBody(entry: entry)
                default: SmallBody(entry: entry)
                }
            }
        }
    }
}

// MARK: - Small (and StandBy)

/// 158 pt square. StandBy shows this size full-bleed and scaled up, so the picture runs edge to edge
/// (the widget turns content margins off) and the few words keep their own 12 pt inset.
private struct SmallBody: View {
    var entry: LighthouseEntry

    var body: some View {
        ZStack(alignment: .bottom) {
            WidgetBackdrop(entry: entry)
            switch entry.moment {
            case .night:
                EmptyView()    // The painting has the clock and "Lamp lit 3h 12m" built in.
            case .ready:
                BottomScrim().frame(height: 92)
                VStack(alignment: .leading, spacing: 0) {
                    if let streak = entry.streakShort { StreakChip(text: streak) }
                    Spacer(minLength: 0)
                    LightLampButton(showsIcon: false, fillsWidth: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(12)
            case .resting, .welcome, .morning:
                BottomScrim().frame(height: 96)
                VStack(alignment: .leading, spacing: 0) {
                    if !entry.isMorning, let streak = entry.streakShort { StreakChip(text: streak) }
                    Spacer(minLength: 0)
                    if let line = entry.restingLine {
                        WidgetCaption(lead: line, detail: nil, storyVoice: entry.isMorning, leadSize: 16)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(12)
            }
        }
    }
}

// MARK: - Medium

/// 338 x 158 pt. The picture fills it; the words and the button sit on a bar along the bottom.
private struct MediumBody: View {
    var entry: LighthouseEntry

    var body: some View {
        ZStack(alignment: .bottom) {
            WidgetBackdrop(entry: entry)
            switch entry.moment {
            case .night:
                EmptyView()
            case .ready:
                BottomScrim().frame(height: 90)
                HStack(alignment: .bottom, spacing: 12) {
                    WidgetCaption(lead: entry.streakTitle, detail: entry.bestLine ?? entry.shipsInPort)
                    Spacer(minLength: 0)
                    LightLampButton()
                }
                .padding(14)
            case .resting, .welcome:
                BottomScrim().frame(height: 90)
                HStack(alignment: .bottom, spacing: 12) {
                    if case .welcome = entry.moment {
                        WidgetCaption(lead: entry.restingLine ?? "", detail: nil)
                    } else {
                        WidgetCaption(lead: entry.streakTitle, detail: entry.bestLine ?? entry.shipsInPort)
                    }
                    Spacer(minLength: 0)
                    if case .resting = entry.moment, let line = entry.restingLine {
                        Text(line)
                            .font(SurfaceStyle.label(13, weight: .semibold))
                            .foregroundStyle(SurfaceStyle.moonlight)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.black.opacity(0.4)))
                    }
                }
                .padding(14)
            case .morning:
                BottomScrim(strength: 0.72).frame(height: 96)
                HStack(alignment: .bottom, spacing: 12) {
                    WidgetCaption(lead: entry.restingLine ?? "", detail: entry.streakTitle, storyVoice: true, leadSize: 19)
                    Spacer(minLength: 0)
                }
                .padding(14)
            }
        }
    }
}

// MARK: - Large

/// 338 x 354 pt. The picture on top; below it a quiet board: how the night stands, in a few lines.
private struct LargeBody: View {
    var entry: LighthouseEntry

    var body: some View {
        VStack(spacing: 0) {
            WidgetBackdrop(entry: entry)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            board
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black)
        }
    }

    @ViewBuilder private var board: some View {
        switch entry.moment {
        case .night(let night):
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(night.night.shipName)
                        .font(SurfaceStyle.story(20))
                        .foregroundStyle(SurfaceStyle.cream)
                    Spacer(minLength: 8)
                    Text(night.lamp.phrase)
                        .font(SurfaceStyle.label(13, weight: .semibold))
                        .foregroundStyle(SurfaceStyle.moonlight)
                }
                VoyageBar(litAt: night.night.litAt, arrival: night.voyageEnd)
                HStack {
                    Text("In port by \(night.voyageEnd.formatted(date: .omitted, time: .shortened))")
                    Spacer(minLength: 8)
                    Text(entry.streakTitle)
                }
                .font(SurfaceStyle.label(12))
                .foregroundStyle(SurfaceStyle.mist)
                .lineLimit(1)
            }
        case .morning:
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.restingLine ?? "")
                    .font(SurfaceStyle.story(21))
                    .foregroundStyle(SurfaceStyle.cream)
                    .lineLimit(2)
                Text([entry.streakTitle, entry.shipsInPort].compactMap { $0 }.joined(separator: " · "))
                    .font(SurfaceStyle.label(13))
                    .foregroundStyle(SurfaceStyle.mist)
                    .lineLimit(1)
            }
        case .ready:
            VStack(alignment: .leading, spacing: 10) {
                boardHeadline
                LightLampButton(fillsWidth: true)
            }
        case .resting, .welcome:
            HStack(alignment: .bottom) {
                boardHeadline
                Spacer(minLength: 8)
                if let line = entry.restingLine {
                    Text(line)
                        .font(SurfaceStyle.label(13, weight: .semibold))
                        .foregroundStyle(SurfaceStyle.moonlight)
                }
            }
        }
    }

    private var boardHeadline: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.streakTitle)
                .font(SurfaceStyle.story(20))
                .foregroundStyle(SurfaceStyle.cream)
                .lineLimit(1)
            // Before the first ship there is nothing to add (no "No ships yet" placeholder).
            let detail = [entry.bestLine, entry.shipsInPort].compactMap { $0 }.joined(separator: " · ")
            if !detail.isEmpty {
                Text(detail)
                    .font(SurfaceStyle.label(13))
                    .foregroundStyle(SurfaceStyle.mist)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Tinted Home Screen

/// The mark and the words, for a Home Screen tinted by the player's own colour. The lamp and the
/// one thing to act on carry `.widgetAccentable()`, so they take the tint; the rest stays white.
private struct TintedBody: View {
    var entry: LighthouseEntry
    var family: WidgetFamily

    private var isLarge: Bool { family == .systemLarge || family == .systemExtraLarge }
    private var isSmall: Bool { family != .systemMedium && !isLarge }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                LighthouseGlyph(lamp: lamp)
                    .font(.system(size: isSmall ? 26 : 32))
                    .frame(width: isSmall ? 30 : 38, height: isSmall ? 30 : 38)
                    .widgetAccentable()
                Spacer(minLength: 0)
                if let streak = entry.streakShort {
                    Text(streak).font(SurfaceStyle.label(13, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(isSmall ? 14 : 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var lamp: LampLevel {
        if case .night(let night) = entry.moment { return night.lamp.resting }
        return .steady
    }

    @ViewBuilder private var footer: some View {
        switch entry.moment {
        case .night(let night):
            SceneClockText(.live)
                .font(SurfaceStyle.clock(isSmall ? 38 : 52))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .widgetAccentable()
            LampLitText(litAt: night.night.litAt)
                .font(SurfaceStyle.label(13, weight: .semibold))
                .foregroundStyle(.secondary)
        case .ready:
            LightLampButton(showsIcon: false, fillsWidth: isSmall)
        case .morning:
            Text(entry.restingLine ?? "")
                .font(SurfaceStyle.story(isSmall ? 16 : 20))
                .lineLimit(2)
                .widgetAccentable()
        case .resting, .welcome:
            Text(entry.restingLine ?? entry.streakTitle)
                .font(SurfaceStyle.label(isSmall ? 14 : 16, weight: .semibold))
                .lineLimit(2)
        }
    }
}

// MARK: - Lock Screen

/// The lamp inside a ring that fills as the ship nears port; before and after the night, the lamp
/// on the system's own backdrop. Always a mark, never a painting: the Lock Screen tints everything.
private struct AccessoryCircularBody: View {
    var entry: LighthouseEntry

    var body: some View {
        switch entry.moment {
        case .night(let night):
            ProgressView(timerInterval: voyage(night), countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                LighthouseGlyph(lamp: night.lamp.resting)
                    .font(.system(size: 20))
                    .widgetAccentable()
            }
            .progressViewStyle(.circular)
        case .ready:
            // A button on the Lock Screen runs the same intent once the phone is unlocked.
            Button(intent: LightTheLampIntent()) { mark(.steady) }
                .buttonStyle(.plain)
        case .morning:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "sunrise.fill").font(.system(size: 22)).widgetAccentable()
            }
        case .resting, .welcome:
            mark(.steady)
        }
    }

    private func voyage(_ night: LighthouseMoment.Night) -> ClosedRange<Date> {
        let litAt = night.night.litAt
        return litAt...max(night.voyageEnd, litAt.addingTimeInterval(1))
    }

    private func mark(_ lamp: LampLevel) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                LighthouseGlyph(lamp: lamp).font(.system(size: 20)).widgetAccentable()
                if let streak = entry.streak >= 1 ? "\(entry.streak)" : nil {
                    Text(streak).font(SurfaceStyle.label(12, weight: .semibold))
                }
            }
        }
    }
}

private struct AccessoryRectangularBody: View {
    var entry: LighthouseEntry

    var body: some View {
        switch entry.moment {
        case .night(let night):
            HStack(spacing: 8) {
                LighthouseGlyph(lamp: night.lamp.resting)
                    .font(.system(size: 22))
                    .frame(width: 26)
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 3) {
                    LampLitText(litAt: night.night.litAt)
                        .font(SurfaceStyle.label(14, weight: .semibold))
                        .widgetAccentable()
                    Text(night.night.shipName)
                        .font(SurfaceStyle.label(12))
                        .foregroundStyle(.secondary)
                    VoyageBar(litAt: night.night.litAt, arrival: night.voyageEnd)
                }
                .lineLimit(1)
            }
        case .ready:
            Button(intent: LightTheLampIntent()) {
                row(title: "Light the lamp", detail: entry.streakTitle, lamp: .steady)
            }
            .buttonStyle(.plain)
        case .morning:
            row(title: entry.restingLine ?? "", detail: entry.streakTitle, lamp: .steady)
        case .resting, .welcome:
            row(title: entry.restingLine ?? entry.streakTitle, detail: entry.restingLine == nil ? nil : entry.streakTitle, lamp: .steady)
        }
    }

    private func row(title: String, detail: String?, lamp: LampLevel) -> some View {
        HStack(spacing: 8) {
            LighthouseGlyph(lamp: lamp)
                .font(.system(size: 22))
                .frame(width: 26)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(SurfaceStyle.label(14, weight: .semibold)).widgetAccentable()
                if let detail { Text(detail).font(SurfaceStyle.label(12)).foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

/// One line above the clock. Text and a symbol only: the system draws inline widgets itself.
private struct AccessoryInlineBody: View {
    var entry: LighthouseEntry

    var body: some View {
        switch entry.moment {
        case .night(let night):
            Label { LampLitText(litAt: night.night.litAt) } icon: { Image(systemName: "light.beacon.max.fill") }
        case .ready:
            Label("Light the lamp", systemImage: "light.beacon.max.fill")
        case .morning:
            Label(entry.restingLine ?? "", systemImage: "sunrise.fill")
        case .resting, .welcome:
            Label(entry.restingLine ?? entry.streakTitle, systemImage: "light.beacon.max.fill")
        }
    }
}

// MARK: - Night Clock

/// The "Night Clock" widget: a bedside clock first, with the lighthouse around it. Made for StandBy,
/// which shows small widgets full-bleed, side by side. The painting and its clock are always there,
/// whether or not the lamp is lit and even after wake-up, because a clock you can't read at 6:31 is
/// not a clock. When the lamp isn't lit the scene is simply dark, and the one tap lights it.
struct NightClockWidgetView: View {
    var entry: LighthouseEntry
    var family: WidgetFamily

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Group {
            if renderingMode == .accented {
                TintedClock(entry: entry)
            } else {
                NightSceneView(entry.clockScene)
            }
        }
        .widgetURL(entry.clockLink)
    }
}

extension LighthouseEntry {
    /// The scene behind the Night Clock for this moment.
    var clockScene: NightSceneConfiguration {
        switch moment {
        case .night(let night):
            return nightScene(night)
        case .morning(let morning):
            let end = max(morning.arrival, morning.litAt.addingTimeInterval(1))
            return NightSceneConfiguration(world: world, lamp: .steady, voyage: morning.litAt...end, wake: morning.window.end,
                                           clock: .live, caption: .text(Self.arrivalLine(morning, at: date)), rendering: .still)
        case .ready(let window):
            return NightSceneConfiguration(world: world, lamp: .dark, voyage: nil, wake: window.end, clock: .live,
                                           caption: .text("Tap to light the lamp"), rendering: .still)
        case .resting, .welcome:
            let window = state.schedule.upcomingWindow(after: date, calendar: calendar)
            return NightSceneConfiguration(world: world, lamp: .dark, voyage: nil, wake: window.end, clock: .live,
                                           caption: restingLine.map { .text($0) }, rendering: .still)
        }
    }

    var clockLink: URL {
        switch moment {
        case .ready: DeepLink.light
        case .night: DeepLink.night
        case .morning: DeepLink.morning
        case .resting, .welcome: DeepLink.world
        }
    }
}

/// The clock alone, for a tinted Home Screen: big digits and one line.
private struct TintedClock: View {
    var entry: LighthouseEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LighthouseGlyph(lamp: .steady)
                .font(.system(size: 24))
                .widgetAccentable()
            Spacer(minLength: 0)
            SceneClockText(.live)
                .font(SurfaceStyle.clock(52))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .widgetAccentable()
            line
                .font(SurfaceStyle.label(13, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private var line: some View {
        switch entry.moment {
        case .night(let night): LampLitText(litAt: night.night.litAt)
        case .ready: Text("Tap to light the lamp")
        default: Text(entry.restingLine ?? "")
        }
    }
}
