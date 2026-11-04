import SwiftUI
import NightstandCore
import NightstandScenes

/// The morning ceremony: sunrise over the same lighthouse, then "While you slept".
///
/// The scene plays first, on its own, for 3.5 s: the sky warms, the sun clears the sea, the ship
/// docks (or anchors, safe, offshore), the keeper stretches, and anything new settles in. Only
/// then does the card rise, one line at a time. Every outcome gets the same unhurried, warm
/// treatment — a late or waiting ship is told as kindly as a perfect night (brief §6).
/// A tap anywhere skips straight to the full summary.
struct MorningView: View {
    var result: NightResult

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// When the reveal began (nil until the view appears).
    @State private var startedAt: Date?
    /// The scene has reached `reveal == 1`; its timeline can stop.
    @State private var revealDone = false
    /// How far the card has come (see `MorningBeat`).
    @State private var beat = MorningBeat.dawn
    /// Reduce Motion: a pre-dawn veil cross-fades away instead of the scene animating.
    @State private var veil: Double = 1
    @State private var cardSize: CGSize = .zero
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            let closeUp = MorningSceneView.closeUp(sceneConfiguration(reveal: 1), in: Self.fullScreen(geo))
            ZStack(alignment: landscape ? .trailing : .bottom) {
                DS.Morning.predawn.ignoresSafeArea()
                scene
                    // While the scene plays alone it is seen up close; it settles back to the full
                    // painting together with the slide as the card rises.
                    .scaleEffect(isCloseUp ? closeUp.scale : 1, anchor: closeUp.anchor)
                    .offset(sceneShift(in: geo.size, landscape: landscape))
                    .animation(calmMotion ? nil : DS.Morning.settle, value: beat >= .card)
                if calmMotion {
                    DS.Morning.predawn.opacity(veil).ignoresSafeArea().allowsHitTesting(false)
                }
                card(in: geo.size, landscape: landscape)
            }
        }
        .task { await runCeremony() }
    }

    /// Reduce Motion, or VoiceOver (where a long visual build-up only delays the words):
    /// cross-fades, no springs, no rising card.
    private var calmMotion: Bool { reduceMotion || voiceOver }

    private var story: MorningStory { MorningStoryWriter.story(for: result, world: model.state.world) }

    // MARK: Scene

    private var scene: some View {
        TimelineView(.animation(minimumInterval: nil, paused: revealDone || calmMotion)) { context in
            MorningSceneView(sceneConfiguration(reveal: reveal(at: context.date)))
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { skip() }
        .accessibilityElement()
        .accessibilityLabel(MorningCopy.sceneDescription(result))
        .accessibilityAction(named: "Show the summary") { skip() }
    }

    private func sceneConfiguration(reveal: Double) -> MorningSceneConfiguration {
        MorningSceneConfiguration(world: model.world, outcome: result.outcome, newPieceIDs: result.newPieceIDs,
                                  shipName: result.shipName, reveal: reveal, rendering: .animated)
    }

    /// Close in on the ship tying up and the keeper's stretch until the card rises. The art works
    /// out how close (up to 1.7× in portrait; landscape already shows them large). Reduce Motion
    /// and VoiceOver keep the whole painting still.
    private var isCloseUp: Bool { beat < .card && !calmMotion }

    /// The scene ignores the safe area, so it is drawn (and zoomed) at the full screen's size.
    private static func fullScreen(_ geo: GeometryProxy) -> CGSize {
        let insets = geo.safeAreaInsets
        return CGSize(width: geo.size.width + insets.leading + insets.trailing,
                      height: geo.size.height + insets.top + insets.bottom)
    }

    /// The scene's choreography value. It advances linearly with time: the art maps its own
    /// sub-ranges (0.35 sun · 0.65 ship · 0.85 keeper · 1 new pieces) and eases each element
    /// itself, so an extra curve here would distort those milestones.
    private func reveal(at now: Date) -> Double {
        if revealDone || calmMotion { return 1 }
        guard let startedAt else { return 0 }
        return ExperienceEase.clamp(now.timeIntervalSince(startedAt) / DS.Morning.revealDuration)
    }

    /// As the card rises the painting slides up (or left) so the harbor stays in view above it.
    private func sceneShift(in size: CGSize, landscape: Bool) -> CGSize {
        guard beat >= .card || calmMotion, cardSize != .zero else { return .zero }
        return landscape
            ? CGSize(width: -min(cardSize.width * 0.45, size.width * 0.2), height: 0)
            : CGSize(width: 0, height: -min(cardSize.height * 0.5, size.height * 0.24))
    }

    // MARK: Card

    private func card(in size: CGSize, landscape: Bool) -> some View {
        let shown = beat >= .card
        let maxHeight = landscape ? size.height - 24 : size.height * 0.72
        return MorningCard(story: story, stats: MorningCopy.stats(result: result, progress: model.state.progress),
                           pieceKind: newPieceKind, beat: beat, calmMotion: calmMotion, maxHeight: maxHeight,
                           titleFocused: $titleFocused) {
            Feel.tick()
            model.markMorningSeen()
        }
        .frame(maxWidth: landscape ? min(420, size.width * 0.48) : 560)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { cardSize = $0 }
        .padding(landscape ? .trailing : .horizontal, 14)
        .padding(landscape ? .vertical : .bottom, landscape ? 12 : 8)
        // Off-screen until it rises (kept in the layout so its size is known before it moves).
        .offset(shown || calmMotion ? .zero
                : landscape ? CGSize(width: cardSize.width + 60, height: 0) : CGSize(width: 0, height: cardSize.height + 60))
        .opacity(shown ? 1 : 0)
        .allowsHitTesting(shown)
        .accessibilityHidden(!shown)
        // Until the summary is complete, a tap on the card finishes it too.
        .simultaneousGesture(TapGesture().onEnded { if beat < .details { skip() } })
    }

    private var newPieceKind: PieceKind? {
        guard let id = result.newPieceIDs.last else { return nil }
        return model.state.world.pieces.first { $0.id == id }?.kind
    }

    // MARK: Choreography

    private func runCeremony() async {
        // Re-appearing mid-ceremony (the task was cancelled): just show the finished summary.
        guard startedAt == nil else { skip(); return }
        startedAt = .now
        Feel.sunrise()

        if calmMotion {
            withAnimation(.easeInOut(duration: 1.2)) { veil = 0 }
            guard await pause(1.0) else { return }
            withAnimation(.easeInOut(duration: 0.6)) { beat = .card }
            if voiceOver { titleFocused = true }
            Feel.cardLanded()
            for next in [MorningBeat.line1, .line2, .line3] {
                guard await pause(DS.Morning.lineStagger) else { return }
                withAnimation(.easeInOut(duration: 0.5)) { beat = next }
            }
            await finishSummary(animation: .easeInOut(duration: 0.5))
            return
        }

        guard await pause(DS.Morning.revealDuration) else { return }
        revealDone = true
        guard await pause(DS.Morning.cardDelay) else { return }
        withAnimation(DS.Morning.settle) { beat = .card }
        guard await pause(DS.Morning.lineStagger) else { return }
        withAnimation(.easeOut(duration: 0.5)) { beat = .line1 }
        guard await pause(DS.Morning.lineStagger) else { return }
        withAnimation(.easeOut(duration: 0.5)) { beat = .line2 }
        Feel.cardLanded()   // the spring has settled by now
        guard await pause(DS.Morning.lineStagger) else { return }
        withAnimation(.easeOut(duration: 0.5)) { beat = .line3 }
        await finishSummary(animation: .easeOut(duration: 0.6))
    }

    /// The unlock line (one soft haptic and the chime as it settles), then the stats.
    private func finishSummary(animation: Animation) async {
        if story.unlock != nil {
            guard await pause(0.35) else { return }
            withAnimation(calmMotion ? .easeInOut(duration: 0.5) : DS.Morning.settle) { beat = .unlock }
            Feel.pieceUnlocked()
        }
        guard await pause(0.3) else { return }
        withAnimation(animation) { beat = .details }
    }

    /// Sleeps, then says whether the ceremony should carry on (not skipped, view still here).
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled && beat < .details
    }

    /// Straight to the full summary. No extra haptics: the player asked to move on.
    private func skip() {
        guard beat < .details else { return }
        revealDone = true
        withAnimation(.easeOut(duration: 0.35)) {
            veil = 0
            beat = .details
        }
    }
}

/// How far the "While you slept" card has come. Each step is one visible beat.
enum MorningBeat: Int, Comparable {
    case dawn, card, line1, line2, line3, unlock, details

    static func < (lhs: MorningBeat, rhs: MorningBeat) -> Bool { lhs.rawValue < rhs.rawValue }

    static func line(_ index: Int) -> MorningBeat { MorningBeat(rawValue: MorningBeat.line1.rawValue + index) ?? .line3 }
}

// MARK: - The card

/// "While you slept": cream paper, ink type, generous margins (brief §2–3).
private struct MorningCard: View {
    var story: MorningStory
    var stats: [MorningStat]
    var pieceKind: PieceKind?
    var beat: MorningBeat
    var calmMotion: Bool
    var maxHeight: CGFloat
    var titleFocused: AccessibilityFocusState<Bool>.Binding
    var onGoodMorning: () -> Void

    @State private var contentHeight: CGFloat = 0

    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 30
    @ScaledMetric(relativeTo: .body) private var storySize: CGFloat = 20
    @ScaledMetric(relativeTo: .footnote) private var metaSize: CGFloat = 13
    @ScaledMetric(relativeTo: .title3) private var statSize: CGFloat = 24
    @ScaledMetric(relativeTo: .headline) private var buttonSize: CGFloat = 17

    private let padding: CGFloat = 28
    private let buttonArea: CGFloat = 52 + 28 + 20

    var body: some View {
        VStack(spacing: 0) {
            // Only scrolls when Dynamic Type or a long story needs it.
            ScrollView {
                content
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(contentHeight, max(120, maxHeight - buttonArea)))

            Button(action: onGoodMorning) {
                Text("Good morning")
                    .font(DS.Font.label(buttonSize, weight: .semibold))
                    .foregroundStyle(DS.Morning.paper)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 52)
                    .background(DS.Morning.ink, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, padding)
            .padding(.top, 20)
            .padding(.bottom, padding)
            .opacity(beat >= .details ? 1 : 0)
            .disabled(beat < .details)
        }
        .foregroundStyle(DS.Morning.ink)
        .background(DS.Morning.paper, in: RoundedRectangle(cornerRadius: DS.Morning.cardRadius, style: .continuous))
        .shadow(color: DS.Morning.ink.opacity(0.22), radius: 30, y: 12)
        .accessibilityElement(children: .contain)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                Text(story.title)
                    .font(DS.Font.title(titleSize))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(titleFocused)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(story.lines.enumerated()), id: \.offset) { index, line in
                        let shown = beat >= MorningBeat.line(index)
                        Text(line)
                            .font(DS.Font.story(storySize))
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                            .opacity(shown ? 1 : 0)
                            .offset(y: shown || calmMotion ? 0 : 10)
                    }
                }
            }

            if let unlock = story.unlock {
                MorningUnlockLine(text: unlock, kind: pieceKind, shown: beat >= .unlock, calmMotion: calmMotion, size: storySize - 2)
            }

            // The keeper's log paragraph lives in the Keeper's Log; here it only restated the lines
            // above, and leaving it out keeps the harbor in view over a shorter card.
            if !stats.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Rectangle().fill(DS.Morning.hairline).frame(height: 1)
                    MorningStatsRow(stats: stats, valueSize: statSize, labelSize: metaSize)
                }
                .opacity(beat >= .details ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, padding)
        .padding(.top, padding + 2)
        .padding(.bottom, 4)
    }
}

/// "New on the cliff: a blue cottage." A small sage mark settles in beside it, critically
/// damped — the one quiet celebration of the morning. No confetti (brief §5, §8).
private struct MorningUnlockLine: View {
    var text: String
    var kind: PieceKind?
    var shown: Bool
    var calmMotion: Bool
    var size: CGFloat

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: MorningCopy.symbol(for: kind))
                .font(.system(size: size * 0.7, weight: .semibold))
                .foregroundStyle(DS.Morning.paper)
                .frame(width: size * 1.6, height: size * 1.6)
                .background(DS.Morning.sage, in: Circle())
                .scaleEffect(shown || calmMotion ? 1 : 0.4)
                .accessibilityHidden(true)
            Text(text)
                .font(DS.Font.story(size, weight: .medium))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .blur(radius: shown || calmMotion ? 0 : 4)
        }
        .opacity(shown ? 1 : 0)
    }
}

struct MorningStat: Hashable {
    var value: Int
    var label: String
}

/// Three quiet numbers: nights in a row · best · ships in harbor (Flighty-style: one value, one label).
private struct MorningStatsRow: View {
    var stats: [MorningStat]
    var valueSize: CGFloat
    var labelSize: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(stats, id: \.self) { stat in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(stat.value)")
                        .font(DS.Font.label(valueSize, weight: .semibold).monospacedDigit())
                    Text(stat.label)
                        .font(DS.Font.label(labelSize))
                        .foregroundStyle(DS.Morning.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Copy

enum MorningCopy {
    /// Nights in a row · best · ships in harbor. A zero is left out rather than shown as a loss:
    /// after a dark night the first number is the ship waiting offshore, safe (brief §6). The best
    /// run appears only when it says something the run doesn't (`HomeCopy.showsBest`).
    static func stats(result: NightResult, progress: WorldProgress) -> [MorningStat] {
        var stats: [MorningStat] = []
        if result.streakAfter > 0 {
            stats.append(MorningStat(value: result.streakAfter, label: result.streakAfter == 1 ? "night in a row" : "nights in a row"))
        } else if progress.shipsWaiting > 0 {
            stats.append(MorningStat(value: progress.shipsWaiting, label: "waiting offshore"))
        }
        if HomeCopy.showsBest(progress.bestStreak, current: result.streakAfter) {
            stats.append(MorningStat(value: progress.bestStreak, label: "best run"))
        }
        if progress.shipsDocked > 0 {
            stats.append(MorningStat(value: progress.shipsDocked, label: progress.shipsDocked == 1 ? "ship in the harbor" : "ships in the harbor"))
        }
        return stats
    }

    static func symbol(for kind: PieceKind?) -> String {
        switch kind {
        case .ship: "sailboat.fill"
        case .harbor: "water.waves"
        case .building: "house.fill"
        case .flourish, nil: "leaf.fill"
        }
    }

    static func sceneDescription(_ result: NightResult) -> String {
        let ship = "The \(result.shipName)"
        return switch result.outcome {
        case .clearNight, .briefGlance: "Sunrise over the lighthouse. \(ship) is docked in the harbor."
        case .lateArrival: "Sunrise over the lighthouse. \(ship) is coming in, late but safe."
        case .waitedOffshore: "Sunrise over the lighthouse. \(ship) is anchored offshore, safe."
        }
    }
}
