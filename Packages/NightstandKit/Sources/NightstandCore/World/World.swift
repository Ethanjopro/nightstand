import Foundation

/// Coarse growth stages, shared by every world.
public enum WorldStage: Int, Codable, CaseIterable, Comparable, Sendable {
    /// Just the lighthouse on its cliff.
    case lighthouse
    /// The first ships have come in and lie at anchor.
    case ships
    /// A pier, a boathouse and a breakwater: a harbor.
    case harbor
    /// The first cottages on the cliff.
    case village
    /// A small town with a chapel, an inn and lit lanes.
    case town

    public static func < (lhs: WorldStage, rhs: WorldStage) -> Bool { lhs.rawValue < rhs.rawValue }

    public var title: String {
        switch self {
        case .lighthouse: "A lone light"
        case .ships: "Ships at anchor"
        case .harbor: "A little harbor"
        case .village: "Cottages on the cliff"
        case .town: "A town by the light"
        }
    }
}

public enum PieceKind: String, Codable, Sendable {
    case ship, harbor, building, flourish
}

/// One thing a docked ship adds to the world. Pieces unlock in order, one per ship,
/// and are never taken away.
public struct WorldPiece: Codable, Hashable, Identifiable, Sendable {
    /// Stable identifier the art uses to draw this piece (e.g. "ship.sloop").
    public var id: String
    /// Short phrase for the morning card, e.g. "a blue cottage".
    public var name: String
    public var kind: PieceKind
    /// The stage this piece belongs to.
    public var stage: WorldStage

    public init(id: String, name: String, kind: PieceKind, stage: WorldStage) {
        self.id = id
        self.name = name
        self.kind = kind
        self.stage = stage
    }
}

/// A world the lamp can grow. Only the Lighthouse exists today; new worlds conform to this.
public protocol World: Sendable {
    var id: String { get }
    var name: String { get }
    /// Pieces in unlock order. Docked ship N (1-based) unlocks `pieces[N-1]`.
    var pieces: [WorldPiece] { get }
}

public extension World {
    /// Pieces built after `shipsDocked` ships have come in.
    func unlockedPieces(shipsDocked: Int) -> [WorldPiece] {
        Array(pieces.prefix(max(0, shipsDocked)))
    }

    /// Pieces that docking takes from `before` to `after` ships unlocks.
    func newPieces(from before: Int, to after: Int) -> [WorldPiece] {
        guard after > before else { return [] }
        let lo = min(max(0, before), pieces.count)
        let hi = min(max(0, after), pieces.count)
        return Array(pieces[lo..<hi])
    }

    func stage(shipsDocked: Int) -> WorldStage {
        unlockedPieces(shipsDocked: shipsDocked).last?.stage ?? .lighthouse
    }

    func snapshot(of progress: WorldProgress) -> WorldSnapshot {
        WorldSnapshot(
            worldID: id,
            unlockedPieceIDs: unlockedPieces(shipsDocked: progress.shipsDocked).map(\.id),
            stage: stage(shipsDocked: progress.shipsDocked),
            shipsDocked: progress.shipsDocked,
            shipsWaiting: progress.shipsWaiting,
            streak: progress.currentStreak
        )
    }
}

/// Everything the art needs to draw a world, small enough to ride along in a Live Activity.
public struct WorldSnapshot: Codable, Hashable, Sendable {
    public var worldID: String
    public var unlockedPieceIDs: [String]
    public var stage: WorldStage
    public var shipsDocked: Int
    public var shipsWaiting: Int
    public var streak: Int

    public init(worldID: String, unlockedPieceIDs: [String], stage: WorldStage, shipsDocked: Int, shipsWaiting: Int, streak: Int) {
        self.worldID = worldID
        self.unlockedPieceIDs = unlockedPieceIDs
        self.stage = stage
        self.shipsDocked = shipsDocked
        self.shipsWaiting = shipsWaiting
        self.streak = streak
    }

    public func has(_ pieceID: String) -> Bool { unlockedPieceIDs.contains(pieceID) }

    public static let empty = WorldSnapshot(worldID: LighthouseWorld.worldID, unlockedPieceIDs: [], stage: .lighthouse, shipsDocked: 0, shipsWaiting: 0, streak: 0)

    /// A snapshot with the first `ships` pieces of the Lighthouse unlocked (previews, renders, debug).
    public static func lighthouse(ships: Int, waiting: Int = 0, streak: Int = 0) -> WorldSnapshot {
        LighthouseWorld().snapshot(of: WorldProgress(shipsDocked: ships, shipsWaiting: waiting, currentStreak: streak))
    }
}

public enum Worlds {
    public static let lighthouse = LighthouseWorld()
    public static let all: [any World] = [lighthouse]

    public static func world(id: String) -> any World {
        all.first { $0.id == id } ?? lighthouse
    }
}
