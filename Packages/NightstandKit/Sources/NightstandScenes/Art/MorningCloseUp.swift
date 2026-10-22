import SwiftUI
import NightstandCore

/// A closer look while the morning scene plays alone, before the "While you slept" card rises.
///
/// The portrait framing (`SceneCamera.morning`) keeps the lower half for the card, so on its own
/// the payoff happens at thumbnail size: a 14 pt keeper, a ship tying up in the top third. Until
/// the card comes the app zooms the painting with a `scaleEffect`, and this works out how far and
/// about which point: as close as 1.7× while everything worth watching stays in frame, and the
/// painting still covers the screen. What is worth watching depends on the night:
///  - always the tower, finial to foot, with the keeper on the gallery;
///  - the berth, where a good night's ship ties up (and the sun rises beside it);
///  - a late ship still out on the water, or a ship riding at anchor offshore;
///  - whatever is built this morning, wherever it settles.
/// A wide subject (a late or waiting ship, a piece built up on the village plateau) gets a gentler
/// zoom; one that can't be framed any closer gets none.
enum MorningCloseUp {
    static let maxScale: CGFloat = 1.7

    static func framing(_ configuration: MorningSceneConfiguration, in size: CGSize) -> (scale: CGFloat, anchor: UnitPoint) {
        let none = (scale: CGFloat(1), anchor: UnitPoint.center)
        let w = size.width, h = size.height
        // Landscape already draws the tower ~150 pt tall beside the card.
        guard w > 0, h > 0, w < h else { return none }
        let cam = SceneCamera.morning(size)
        let world = subject(configuration)
        let a = cam.point(CGPoint(x: world.minX, y: world.minY))
        let b = cam.point(CGPoint(x: world.maxX, y: world.maxY))
        // Clear of the screen's edges; the top inset keeps the finial below the Dynamic Island.
        let side = w * 0.04, top = h * 0.11, bottom = h * 0.12

        var s = maxScale
        while s > 1.04 {
            if let ax = anchor(lo: a.x, hi: b.x, scale: s, length: w, insets: (side, side), target: w / 2),
               let ay = anchor(lo: a.y, hi: b.y, scale: s, length: h, insets: (top, bottom), target: h * 0.45) {
                return (s, UnitPoint(x: ax / w, y: ay / h))
            }
            s -= 0.02
        }
        return none
    }

    /// What the morning is about, in world units.
    static func subject(_ c: MorningSceneConfiguration) -> CGRect {
        // The tower from finial to foot, the keeper on the sun side of the gallery.
        var r = CGRect(x: -16, y: -137, width: 32, height: 97)
        switch c.outcome {
        case .clearNight, .briefGlance:
            // Tonight's ship at the berth, mast to waterline; the sun rises at x −150, inside this.
            r = r.union(CGRect(x: -190, y: -4, width: 38, height: 34))
        case .lateArrival:
            // Still gliding in when the morning settles (MorningCanvas.ship ends at x −248).
            r = r.union(CGRect(x: -258, y: -16, width: 26, height: 25))
        case .waitedOffshore:
            // Riding at anchor beyond the rocks (the first waiting spot).
            let spot = Geo.waitingSpot(0)
            r = r.union(CGRect(x: spot.x - 7, y: spot.y - 12, width: 14, height: 15))
        }
        let ids = Set(c.newPieceIDs.filter { c.world.has($0) })
        if !ids.isEmpty {
            let fresh = WorldArt.cached(world: MorningCanvas.only(ids, of: c.world), palette: .sunrise, base: false)
            for painting in [fresh.back, fresh.cove, fresh.land, fresh.harbor, fresh.front, fresh.sky] {
                for mark in painting.marks { r = r.union(mark.path.boundingRect) }
            }
        }
        return r
    }

    /// Where to anchor a zoom by `scale` along one axis (in points), so that `lo…hi` stays inside
    /// the insets and the zoomed painting still covers `0…length`; as near as possible to
    /// centring the subject on `target`. Nil when no anchor works at this scale.
    static func anchor(lo: CGFloat, hi: CGFloat, scale s: CGFloat, length: CGFloat,
                       insets: (lead: CGFloat, trail: CGFloat), target: CGFloat) -> CGFloat? {
        // A zoom about A maps x to A + (x − A)·s. An anchor outside 0…length would pull the
        // painting's edge into view.
        let highest = min(length, (lo * s - insets.lead) / (s - 1))
        let lowest = max(0, (hi * s - (length - insets.trail)) / (s - 1))
        guard lowest <= highest else { return nil }
        let centred = ((lo + hi) / 2 * s - target) / (s - 1)
        return min(max(centred, lowest), highest)
    }
}
