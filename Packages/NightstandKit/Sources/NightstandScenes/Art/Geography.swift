import SwiftUI
import NightstandCore

/// The fixed map of the Lighthouse world, in world units (see `SceneCamera`).
/// Everything that is placed anywhere is placed here, so every scene agrees.
enum Geo {
    // MARK: Levels
    static let plateau: CGFloat = -40        // cliff top the lighthouse stands on
    static let terrace: CGFloat = -10        // a ledge halfway down (the inn, the square)
    static let quay: CGFloat = 22            // the landing at the cliff's foot
    static let backHill: CGFloat = -50       // the rise behind the village (chapel, windmill)

    // MARK: Lighthouse
    static let towerFoot = CGPoint(x: 0, y: plateau)
    static let lamp = CGPoint(x: 0, y: -113)
    static let gallery: CGFloat = -102

    // MARK: Harbor
    static let pierRoot: CGFloat = -122
    static let pierEnd: CGFloat = -192
    static let pierDeck: CGFloat = 20
    /// Where tonight's ship ties up (hull centre at the waterline).
    static let berth = CGPoint(x: -176, y: 26)
    static let breakwaterY: CGFloat = 46
    static let breakwaterEnd: CGFloat = -246

    // MARK: The voyage
    /// The ship follows the horizon, then turns in past the breakwater light to the berth.
    static let routeY: CGFloat = 4
    static let harborTurn = CGPoint(x: -268, y: 6)

    /// Anchorage beyond the offshore rocks for ships that waited out a dark night.
    static let offshoreRocks = CGPoint(x: -268, y: 19)
    static func waitingSpot(_ i: Int) -> CGPoint {
        let spots = [CGPoint(x: -274, y: 6.5), CGPoint(x: -252, y: 5), CGPoint(x: -294, y: 5), CGPoint(x: -236, y: 4)]
        return spots[i % spots.count]
    }

    /// Ship position along the voyage, 0 = far horizon (`startX`), 1 = at the berth.
    /// Returns the waterline centre and a perspective scale (farther = smaller).
    static func voyage(_ p: Double, startX: CGFloat) -> (point: CGPoint, scale: CGFloat) {
        let p = CGFloat(min(1, max(0, p)))
        let turnAt: CGFloat = 0.82
        if p <= turnAt {
            let t = p / turnAt
            let x = startX + (harborTurn.x - startX) * t
            return (CGPoint(x: x, y: routeY + (harborTurn.y - routeY) * t * t), 0.62 + 0.13 * t)
        }
        // Ease into the berth along a gentle curve.
        let t = (p - turnAt) / (1 - turnAt)
        let e = t * t * (3 - 2 * t)
        let c = CGPoint(x: -214, y: 8)
        let a = harborTurn, b = berth
        let x = (1 - e) * (1 - e) * a.x + 2 * (1 - e) * e * c.x + e * e * b.x
        let y = (1 - e) * (1 - e) * a.y + 2 * (1 - e) * e * c.y + e * e * b.y
        return (CGPoint(x: x, y: y), 0.75 + 0.25 * e)
    }

    // MARK: Land

    /// The headland: quay, terrace, cliff face, plateau. Drawn once, seeded, never changes.
    static let land: Path = {
        let top: [CGPoint] = [
            pt(-128, 40), pt(-126, quay), pt(-92, quay - 0.4), pt(-66, quay), pt(-62, 15), pt(-61, 6),
            pt(-60, terrace + 1), pt(-44, terrace - 0.6), pt(-30, terrace), pt(-27, -18), pt(-24, -26),
            pt(-21, -33), pt(-17, plateau + 0.5), pt(-6, plateau - 0.6), pt(20, plateau),
            pt(60, plateau + 0.4), pt(100, plateau - 1), pt(140, plateau - 2), pt(200, plateau - 3),
            pt(300, plateau - 2), pt(700, plateau - 2),
            // The headland's foot meets the sea in a low waterline, so calm water lies in front
            // of it: the land is a band, never a block that fills the lower frame.
            pt(700, 64), pt(300, 63), pt(200, 66), pt(120, 64.5), pt(60, 67), pt(10, 65), pt(-30, 66),
            pt(-64, 61), pt(-92, 55), pt(-112, 48),
        ]
        return .hand(top, wobble: 0.7, seed: 11, sharp: [1, 3, 6, 8, 20, 21])
    }()

    /// The rise behind the village, one value step away from the cliff.
    static let hill: Path = {
        let pts: [CGPoint] = [
            pt(14, plateau + 2), pt(40, -45), pt(70, -49), pt(100, -52), pt(150, -54), pt(220, -51),
            pt(320, -49), pt(700, -48), pt(700, plateau + 4),
        ]
        return .hand(pts, wobble: 0.6, seed: 12, sharp: [0, 7, 8])
    }()

    /// Darker strata on the cliff face: a few short ledges, never a texture.
    static let ledges: Path = {
        /// A long tapering sliver along a bedding plane: thickest in the middle, nothing at the ends.
        func stratum(_ a: CGPoint, _ m: CGPoint, _ b: CGPoint, thickness t: CGFloat, seed: UInt64) -> Path {
            .hand([a, pt((a.x + m.x) / 2, (a.y + m.y) / 2 - 0.2), m, pt((m.x + b.x) / 2, (m.y + b.y) / 2 - 0.2), b,
                   pt((m.x + b.x) / 2, (m.y + b.y) / 2 + t * 0.7), pt(m.x, m.y + t), pt((a.x + m.x) / 2, (a.y + m.y) / 2 + t * 0.7)],
                  wobble: 0.15, seed: seed, sharp: [0, 4], round: 0.6)
        }
        var p = Path()
        p.addPath(stratum(pt(-24, -21.6), pt(-6, -20.8), pt(16, -22), thickness: 1.5, seed: 21))
        p.addPath(stratum(pt(-46, -4.6), pt(-18, -3.8), pt(10, -5.2), thickness: 1.7, seed: 22))
        p.addPath(stratum(pt(-60, 11), pt(-30, 12), pt(2, 10.6), thickness: 1.6, seed: 23))
        p.addPath(stratum(pt(-124, 28.4), pt(-96, 29), pt(-68, 28), thickness: 1.4, seed: 24))
        p.addPath(stratum(pt(-46, 40), pt(-8, 41.2), pt(34, 39.6), thickness: 1.9, seed: 25))
        return p
    }()

    /// Foreground boulders at the cliff's foot (the nearest layer): faceted, not pebbles.
    static let foreRocks: Path = {
        var p = Path()
        p.addPath(.hand([pt(-82, 64), pt(-78, 56), pt(-68, 52), pt(-58, 55), pt(-52, 62), pt(-54, 66)], wobble: 0.5, seed: 31, round: 0.35))
        p.addPath(.hand([pt(-56, 68), pt(-50, 61), pt(-38, 58), pt(-28, 62), pt(-24, 69)], wobble: 0.5, seed: 32, round: 0.35))
        p.addPath(.hand([pt(-98, 62), pt(-95, 56), pt(-88, 55), pt(-84, 62)], wobble: 0.4, seed: 33, round: 0.35))
        return p
    }()

    /// The turf along the cliff top, by day. (At night grass is the cliff colour and vanishes.)
    static let turf: Path = {
        let pts: [CGPoint] = [
            pt(-18.4, plateau + 0.2), pt(-6, plateau - 0.8), pt(20, plateau - 0.2), pt(60, plateau + 0.2), pt(100, plateau - 1.2),
            pt(140, plateau - 2.2), pt(200, plateau - 3.2), pt(300, plateau - 2.2), pt(700, plateau - 2.2),
            pt(700, plateau + 2.6), pt(300, plateau + 2.4), pt(140, plateau + 2.6), pt(60, plateau + 3.4), pt(20, plateau + 2.8),
            pt(-4, plateau + 3.6), pt(-12, plateau + 2.2), pt(-17.6, plateau + 1.4),
        ]
        return .hand(pts, wobble: 0.3, seed: 13, round: 0.5)
    }()

    /// Two low rocks out in the bay; ships that waited offshore anchor beyond them.
    static let bayRocks: Path = {
        let c = offshoreRocks
        var p = Path()
        p.addPath(.hand([c + pt(-12, 2), c + pt(-7, -5), c + pt(1, -6), c + pt(6, 0), c + pt(4, 3)], wobble: 0.5, seed: 41))
        p.addPath(.hand([c + pt(5, 3), c + pt(9, -2.4), c + pt(15, -1.6), c + pt(18, 3)], wobble: 0.4, seed: 42))
        return p
    }()

    /// A far headland on the left horizon, barely there (layer 2 of 5).
    static let farHeadland: Path = {
        .hand([pt(-520, 0.5), pt(-500, -4.6), pt(-470, -7.4), pt(-438, -6), pt(-410, -2.2), pt(-388, 0.5)], wobble: 0.4, seed: 51, sharp: [0, 5])
    }()
}
