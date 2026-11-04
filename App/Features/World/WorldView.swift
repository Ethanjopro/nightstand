import SwiftUI
import NightstandCore
import NightstandScenes

/// The world, large, and a gentle record of how it grew: what each good night built, in order,
/// the ships that came home and any still waiting offshore.
///
/// It only ever looks back. No locks, no empty slots, no "next unlock in…" (brief §6, after
/// Finch and Gentler Streak): the world is a keepsake, not a checklist.
struct WorldView: View {

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 30
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17
    @ScaledMetric(relativeTo: .footnote) private var metaSize: CGFloat = 13

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 32) {
                    heading
                    harbor
                    if !record.isEmpty { built }
                }
                .padding(.horizontal, 24)
                .padding(.top, 20 + DS.Morning.cardRadius * 0.6)
                .padding(.bottom, 48)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The page rises over the painting with the morning card's rounded edge: a clean
                // line, where a fade from dark sea into cream went muddy in between.
                .background(
                    UnevenRoundedRectangle(topLeadingRadius: DS.Morning.cardRadius, topTrailingRadius: DS.Morning.cardRadius,
                                           style: .continuous)
                        .fill(DS.Morning.paper)
                        .shadow(color: DS.Morning.ink.opacity(0.22), radius: 18, y: -4)
                )
                .padding(.top, -DS.Morning.cardRadius)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .ignoresSafeArea(edges: .top)
        .background(DS.Morning.paper.ignoresSafeArea())
        .foregroundStyle(DS.Morning.ink)
        .overlay(alignment: .topTrailing) {
            HomeCircleButton(symbol: "xmark", label: "Done") { dismiss() }
                .padding(.top, 14)
                .padding(.trailing, 16)
        }
        .presentationDragIndicator(.hidden)
    }

    // MARK: Sections

    private var hero: some View {
        TimelineView(.everyMinute) { context in
            let window = model.state.schedule.upcomingWindow(after: context.date, calendar: .current)
            WorldDioramaView(DioramaConfiguration(
                world: model.world,
                sky: SkyTime.at(context.date, window: window),
                lamp: model.state.activeNight == nil ? nil : model.currentLamp,
                rendering: .animated))
        }
        .containerRelativeFrame(.vertical) { height, _ in height * 0.5 }
        .clipped()
        .accessibilityElement()
        .accessibilityLabel(HomeCopy.worldDescription(model.world))
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.world.stage.title)
                .font(DS.Font.title(titleSize))
                .accessibilityAddTraits(.isHeader)
            Text(WorldCopy.subtitle(world: model.world, catalogCount: model.state.world.pieces.count))
                .font(DS.Font.label(metaSize + 2))
                .foregroundStyle(DS.Morning.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var harbor: some View {
        let world = model.world
        if world.shipsDocked > 0 || world.shipsWaiting > 0 {
            VStack(alignment: .leading, spacing: 10) {
                WorldSectionLabel(text: "In the harbor", size: metaSize)
                if world.shipsDocked > 0 {
                    Text(WorldCopy.dockedNames(world.shipsDocked))
                        .font(DS.Font.story(bodySize))
                        .lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if world.shipsWaiting > 0 {
                    Text(WorldCopy.waiting(shipsDocked: world.shipsDocked, shipsWaiting: world.shipsWaiting))
                        .font(DS.Font.story(bodySize))
                        .italic()
                        .lineSpacing(5)
                        .foregroundStyle(DS.Morning.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var built: some View {
        VStack(alignment: .leading, spacing: 18) {
            WorldSectionLabel(text: "Built so far", size: metaSize)
            ForEach(stages, id: \.self) { stage in
                let entries = record.filter { $0.piece.stage == stage }
                VStack(alignment: .leading, spacing: 0) {
                    Text(stage.title)
                        .font(DS.Font.story(bodySize, weight: .semibold))
                        .padding(.bottom, 8)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(entries.enumerated()), id: \.element.piece.id) { index, entry in
                        WorldRecordRow(entry: entry, isFirst: index == 0, isLast: index == entries.count - 1,
                                       bodySize: bodySize, metaSize: metaSize)
                    }
                }
            }
        }
    }

    // MARK: Data

    /// Everything built, in the order it arrived, with the morning it arrived when we still know it.
    private var record: [WorldRecordEntry] {
        let pieces = model.state.world.unlockedPieces(shipsDocked: model.state.progress.shipsDocked)
        var arrivals: [String: Date] = [:]
        // recentNights is newest first; each piece arrives exactly once.
        for night in model.state.recentNights {
            for id in night.newPieceIDs { arrivals[id] = night.endedAt }
        }
        return pieces.map { WorldRecordEntry(piece: $0, arrived: arrivals[$0.id]) }
    }

    private var stages: [WorldStage] {
        var seen: [WorldStage] = []
        for entry in record where !seen.contains(entry.piece.stage) { seen.append(entry.piece.stage) }
        return seen
    }
}

struct WorldRecordEntry: Hashable {
    var piece: WorldPiece
    var arrived: Date?
}

/// One thing built: a small sage mark on a thread that runs through its stage, the piece's name,
/// and the morning it arrived.
private struct WorldRecordRow: View {
    var entry: WorldRecordEntry
    var isFirst: Bool
    var isLast: Bool
    var bodySize: CGFloat
    var metaSize: CGFloat

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                // The thread: continuous through a stage, ending at its first and last pieces.
                VStack(spacing: 0) {
                    Rectangle().fill(isFirst ? .clear : DS.Morning.hairline).frame(width: 1.5)
                    Rectangle().fill(isLast ? .clear : DS.Morning.hairline).frame(width: 1.5)
                }
                Image(systemName: MorningCopy.symbol(for: entry.piece.kind))
                    .font(.system(size: bodySize * 0.62, weight: .semibold))
                    .foregroundStyle(DS.Morning.paper)
                    .frame(width: bodySize * 1.55, height: bodySize * 1.55)
                    .background(DS.Morning.sage, in: Circle())
            }
            .frame(width: bodySize * 1.55)
            .frame(maxHeight: .infinity)
            .accessibilityHidden(true)

            Text(WorldCopy.capitalized(entry.piece.name))
                .font(DS.Font.story(bodySize))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 9)

            if let arrived = entry.arrived {
                Text(arrived.formatted(.dateTime.month(.abbreviated).day()))
                    .font(DS.Font.label(metaSize))
                    .foregroundStyle(DS.Morning.inkSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WorldCopy.rowDescription(entry))
    }
}

private struct WorldSectionLabel: View {
    var text: String
    var size: CGFloat

    var body: some View {
        Text(text)
            .font(DS.Font.label(size))
            .foregroundStyle(DS.Morning.inkSecondary)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Copy

enum WorldCopy {
    static func subtitle(world: WorldSnapshot, catalogCount: Int) -> String {
        let ships = world.shipsDocked
        if ships == 0 { return "Every ship that comes home builds something here." }
        let home = ships == 1 ? "1 ship has come home" : "\(ships) ships have come home"
        let built = world.unlockedPieceIDs.count
        if built >= catalogCount { return "\(home). The town is complete, and still they come." }
        return built == 1 ? "\(home), and built 1 thing." : "\(home), and built \(built) things."
    }

    /// Docked ships in the order they came in. Waiting ships are always the newest, so the
    /// docked ones are simply ships 0..<docked. Names repeat after the list runs out; each is
    /// shown once.
    static func dockedNames(_ docked: Int) -> String {
        let unique = min(docked, ShipNames.names.count)
        let names = (0..<unique).map { ShipNames.name(forShip: $0) }
        return names.joined(separator: " · ")
    }

    /// "The Juniper is waiting offshore, safe and close. She'll come in with your next good night."
    static func waiting(shipsDocked: Int, shipsWaiting: Int) -> String {
        let names = (shipsDocked..<(shipsDocked + shipsWaiting)).map { "the \(ShipNames.name(forShip: $0))" }
        let list = names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " and " + names.last!
        if names.count == 1 {
            return "\(capitalized(list)) is waiting offshore, safe and close. She'll come in with your next good night."
        }
        return "\(capitalized(list)) are waiting offshore, safe and close. They'll come in with your next good night."
    }

    static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    static func rowDescription(_ entry: WorldRecordEntry) -> String {
        let name = capitalized(entry.piece.name)
        guard let arrived = entry.arrived else { return name }
        return "\(name), built \(arrived.formatted(.dateTime.month(.wide).day()))"
    }
}
