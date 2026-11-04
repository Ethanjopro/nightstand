import SwiftUI

/// Maps the one fixed world onto a view.
///
/// World units: the lighthouse is 100 units tall, its foot at x = 0, and the horizon is y = 0
/// (y grows downward, so the sky is negative). The cliff and town lie to the right, the open sea
/// and the ship's route to the left — the ship sails left → right toward port, which is the only
/// direction the system's timer wipes can move (see LivingPainting.swift).
///
/// Every scene (night, morning, diorama) draws the same geography and only chooses a framing,
/// so a piece sits in the same place on the Lock Screen, in a widget and in the app.
struct SceneCamera {
    /// The view being drawn into.
    var size: CGSize
    /// Points per world unit.
    var scale: CGFloat
    /// Where world (0, 0) — the lighthouse's x on the horizon — lands in the view.
    var origin: CGPoint

    var transform: CGAffineTransform {
        CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: origin.x, ty: origin.y)
    }

    func point(_ p: CGPoint) -> CGPoint { CGPoint(x: origin.x + p.x * scale, y: origin.y + p.y * scale) }
    func worldX(screen x: CGFloat) -> CGFloat { (x - origin.x) / scale }
    func worldY(screen y: CGFloat) -> CGFloat { (y - origin.y) / scale }
    var horizonY: CGFloat { origin.y }

    /// The part of the world in view.
    var visible: CGRect {
        CGRect(x: worldX(screen: 0), y: worldY(screen: 0), width: size.width / scale, height: size.height / scale)
    }

    var isWide: Bool { size.width / max(size.height, 1) >= 1.5 }
    var isPortrait: Bool { size.width / max(size.height, 1) < 0.8 }

    /// Margin kept clear of anything important. 14 pt on a 160 pt Lock Screen band (HIG),
    /// scaled with the view so StandBy's 2× presentation keeps the same proportions.
    var margin: CGFloat {
        let base = isWide ? size.height : min(size.width, size.height) * 0.6
        return max(8, base * 14 / 160)
    }
}

extension SceneCamera {
    /// The right edge portrait frames keep in view: the windmill's sails reach +104, and a
    /// half-cut building at the edge reads as a mistake.
    static let villageEdge: CGFloat = 112

    /// The night painting. Wide (Lock Screen band, StandBy): a low horizon, the lighthouse at
    /// ~70% across, open sky on the left for the clock. Tall/square (in-app portrait): the clock
    /// sits in the upper sky and the world below.
    static func night(_ size: CGSize) -> SceneCamera {
        let w = size.width, h = size.height
        if w / max(h, 1) >= 1.5 {
            // Tower = 37.5% of the band: 60 pt in the 160 pt Lock Screen band (the silhouette test size).
            let scale = h * 0.375 / 100
            return SceneCamera(size: size, scale: scale, origin: CGPoint(x: w * 0.78, y: h * 0.715))
        }
        // The village reaches the windmill's sails (+104): keep them in frame with a little air.
        let scale = min(w / 373, h * 0.3 / 100)
        return SceneCamera(size: size, scale: scale, origin: CGPoint(x: w - Self.villageEdge * scale, y: h * 0.64))
    }

    /// The world as a little diorama: harbor, lighthouse and village all in frame, from a
    /// 158 pt square widget to a full-width header.
    static func diorama(_ size: CGSize) -> SceneCamera {
        let w = size.width, h = size.height
        if w / max(h, 1) < 0.8 {
            // Portrait: the home screen, full-bleed. The world spans the width, from the breakwater
            // light (x −254) to just past the windmill's sails (+104), and the horizon sits low
            // (64%), so the lamp lands near the middle, the harbor below it, and near water under
            // the lamp control. The sky above is the header's. Widgets and the world view are never
            // this tall.
            let scale = w / (256 + Self.villageEdge)
            return SceneCamera(size: size, scale: scale, origin: CGPoint(x: 256 * scale, y: h * 0.64))
        }
        // The heart of the world — cove, lighthouse, village — spans x −200…+100 and y −145…+55.
        // Fit that, then let wide frames show more sea on the left.
        let scale = min(w / 365, h / 235)
        let centerX: CGFloat = -76
        var originX = w / 2 - centerX * scale
        // On wide frames keep the lighthouse right of centre so the sea has room to breathe.
        originX = min(originX, w - 110 * scale)
        let originY = h * 0.5 + 45 * scale
        return SceneCamera(size: size, scale: scale, origin: CGPoint(x: originX, y: originY))
    }

    /// Sunrise. Portrait (393×852): the harbor and lighthouse in the top 60%, horizon just below
    /// the middle, the lower 40% calm sea for the "While you slept" card. Landscape: like the night.
    static func morning(_ size: CGSize) -> SceneCamera {
        let w = size.width, h = size.height
        if w / max(h, 1) < 1 {
            let scale = w / 372
            return SceneCamera(size: size, scale: scale, origin: CGPoint(x: w - Self.villageEdge * scale, y: h * 0.5))
        }
        let scale = min(h * 0.40 / 100, w / 520)
        return SceneCamera(size: size, scale: scale, origin: CGPoint(x: w * 0.68, y: h * 0.66))
    }
}
