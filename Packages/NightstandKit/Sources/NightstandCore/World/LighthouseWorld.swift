import Foundation

/// The first (and for now only) world: a lighthouse on a rocky cliff above a cove.
/// Each ship that docks adds one piece: ships at anchor, then a harbor, then a village
/// that becomes a small town on the cliff.
public struct LighthouseWorld: World {
    public static let worldID = "lighthouse"

    public var id: String { Self.worldID }
    public var name: String { "The Lighthouse" }

    public init() {}

    public var pieces: [WorldPiece] { Self.catalog }

    public static let catalog: [WorldPiece] = [
        // More ships
        WorldPiece(id: "ship.sloop", name: "a little sloop", kind: .ship, stage: .ships),
        WorldPiece(id: "ship.fishing", name: "a red fishing boat", kind: .ship, stage: .ships),
        WorldPiece(id: "ship.schooner", name: "a two-masted schooner", kind: .ship, stage: .ships),
        // A harbor
        WorldPiece(id: "harbor.pier", name: "a wooden pier", kind: .harbor, stage: .harbor),
        WorldPiece(id: "harbor.lamps", name: "lamps along the pier", kind: .harbor, stage: .harbor),
        WorldPiece(id: "harbor.boathouse", name: "a boathouse", kind: .harbor, stage: .harbor),
        WorldPiece(id: "ship.rowboat", name: "a rowboat by the pier", kind: .ship, stage: .harbor),
        WorldPiece(id: "harbor.breakwater", name: "a stone breakwater", kind: .harbor, stage: .harbor),
        WorldPiece(id: "harbor.beacon", name: "a green harbor light", kind: .harbor, stage: .harbor),
        // A village on the cliff
        WorldPiece(id: "village.cottage.blue", name: "a blue cottage", kind: .building, stage: .village),
        WorldPiece(id: "village.path", name: "a path up the cliff", kind: .flourish, stage: .village),
        WorldPiece(id: "village.garden", name: "a vegetable garden", kind: .flourish, stage: .village),
        WorldPiece(id: "village.cottage.red", name: "a cottage with a red door", kind: .building, stage: .village),
        WorldPiece(id: "village.windmill", name: "a windmill", kind: .building, stage: .village),
        WorldPiece(id: "village.cottage.chimney", name: "a cottage with a crooked chimney", kind: .building, stage: .village),
        // A small town
        WorldPiece(id: "town.chapel", name: "a little chapel", kind: .building, stage: .town),
        WorldPiece(id: "town.inn", name: "an inn called The Lantern", kind: .building, stage: .town),
        WorldPiece(id: "town.lanes", name: "lamplit lanes", kind: .flourish, stage: .town),
        WorldPiece(id: "town.row", name: "a row of fishermen's houses", kind: .building, stage: .town),
        WorldPiece(id: "town.square", name: "a market square", kind: .flourish, stage: .town),
        WorldPiece(id: "ship.ferry", name: "a ferry", kind: .ship, stage: .town),
        WorldPiece(id: "town.clocktower", name: "a clock tower", kind: .building, stage: .town),
        WorldPiece(id: "flourish.bunting", name: "bunting across the lanes", kind: .flourish, stage: .town),
        WorldPiece(id: "flourish.kites", name: "kites over the cliff", kind: .flourish, stage: .town),
    ]
}

/// Every ship that sails for the lamp has a name. Ship N (0-based) takes `names[N % count]`.
public enum ShipNames {
    public static let names = [
        "Marigold", "Little Wren", "Halcyon", "Juniper", "Puffin", "Saltwater Rose",
        "Morning Star", "Kestrel", "Bluebell", "Lantern Moth", "Seafoam", "Old Faithful",
        "Plover", "Clementine", "North Wind", "Honeybee", "Tern", "Evening Bell",
        "Driftwood", "Lark", "Moonwort", "Cormorant", "Sweet Fern", "Wayfarer",
    ]

    public static func name(forShip index: Int) -> String {
        names[((index % names.count) + names.count) % names.count]
    }
}
