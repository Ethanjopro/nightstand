import SwiftUI

/// Little buildings for the village and town. Flat walls, one roof colour, at most two windows
/// (brief §1: "window detail beyond two lit panes" is left out). At night the windows are lit.
enum Buildings {
    struct House {
        var x0: CGFloat
        var x1: CGFloat
        var ground: CGFloat
        var wall: CGFloat
        var roof: CGFloat
        var wallInk: Ink = .wall
        var roofInk: Ink = .roofTerracotta
        var door: CGFloat? = nil          // door centre x
        var doorInk: Ink = .door
        var windows: [CGFloat] = []       // window centre xs (upper floor)
        var chimney: (x: CGFloat, lean: CGFloat)? = nil
        var seed: UInt64
    }

    static func house(_ h: House, night: Bool) -> Painting {
        var p = Painting()
        let top = h.ground - h.wall
        let mid = (h.x0 + h.x1) / 2
        if let c = h.chimney {
            let base = top - h.roof * 0.35
            p.fill(.hand([pt(c.x - 1.4, base + 2), pt(c.x + 1.4, base + 2), pt(c.x + 1.4 + c.lean, base - 5.6), pt(c.x - 1.4 + c.lean, base - 5.6)],
                         wobble: 0.15, seed: h.seed &+ 1, sharp: [0, 1, 2, 3]), h.roofInk == .roofSlate ? .stone : .roofSlate)
        }
        p.fill(.hand([pt(h.x0, h.ground + 1.2), pt(h.x0 + 0.2, top), pt(h.x1 - 0.2, top), pt(h.x1, h.ground + 1.2)],
                     wobble: 0.22, seed: h.seed, sharp: [0, 3], round: 0.18), h.wallInk)
        // A shallow gable with a little eave overhang.
        p.fill(.hand([pt(h.x0 - 1.3, top + 0.6), pt(mid, top - h.roof), pt(h.x1 + 1.3, top + 0.6)],
                     wobble: 0.25, seed: h.seed &+ 2, sharp: [1], round: 0.3), h.roofInk)
        if let d = h.door {
            p.fill(.hand([pt(d - 1.5, h.ground + 0.6), pt(d - 1.5, h.ground - 4.4), pt(d + 1.5, h.ground - 4.4), pt(d + 1.5, h.ground + 0.6)],
                         seed: h.seed &+ 3, sharp: [0, 1, 2, 3]), night ? .wallShade : h.doorInk)
        }
        var panes = Path()
        for (i, x) in h.windows.enumerated() {
            let y = h.door == nil ? h.ground - h.wall * 0.55 : top + h.wall * 0.42
            panes.addPath(.hand([pt(x - 1.3, y - 1.4), pt(x + 1.3, y - 1.4), pt(x + 1.3, y + 1.3), pt(x - 1.3, y + 1.3)],
                                seed: h.seed &+ 10 &+ UInt64(i), sharp: [0, 1, 2, 3]))
        }
        if !h.windows.isEmpty { p.fill(panes, .window) }
        return p
    }
}

/// Small lights that get a soft glow at night: pier lamps, lane lamps, the inn's lantern.
struct GlowSpot: Hashable {
    var point: CGPoint
    var radius: CGFloat
    var ink: Ink

    func hash(into hasher: inout Hasher) { hasher.combine(point.x); hasher.combine(point.y) }
    static func == (a: GlowSpot, b: GlowSpot) -> Bool { a.point == b.point && a.radius == b.radius }
}
