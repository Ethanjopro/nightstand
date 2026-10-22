import SwiftUI

// MARK: - Hand-drawn geometry
//
// The illustration feels hand-drawn because its geometry is slightly imperfect, not because of
// texture (design brief §1, after Old Man's Journey and Gibbon: Beyond the Trees). Every outline
// is a polygon whose vertices get a small seeded wobble and whose corners are softened.
// The seed is fixed per shape, so a shape is identical on every frame and every device:
// nothing shimmers, and the Live Activity archive is stable.

/// SplitMix64: tiny, fast, deterministic. Never use `SystemRandomNumberGenerator` in art.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in -1…1.
    mutating func signed() -> CGFloat { CGFloat(Double(next() >> 11) / Double(1 << 53)) * 2 - 1 }

    /// Uniform in 0…1.
    mutating func unit() -> CGFloat { CGFloat(Double(next() >> 11) / Double(1 << 53)) }
}

extension Path {
    /// A closed outline through `points`, each vertex nudged by up to `wobble` world units.
    /// Corners are softened by a quadratic curve that starts `round`×half of each adjacent edge
    /// away from the vertex: 1 melts the shape into a pebble (cliffs, rocks), ~0.3 gives the
    /// cut-paper corners of houses and hulls. `sharp` keeps chosen vertices crisp (roof peaks).
    static func hand(_ points: [CGPoint], wobble: CGFloat = 0, seed: UInt64, sharp: Set<Int> = [], round: CGFloat = 1,
                     closed: Bool = true) -> Path {
        var rng = SeededRandom(seed: seed)
        let pts = points.map { p in CGPoint(x: p.x + rng.signed() * wobble, y: p.y + rng.signed() * wobble) }
        var path = Path()
        guard pts.count > 2 else {
            if let first = pts.first { path.move(to: first); pts.dropFirst().forEach { path.addLine(to: $0) } }
            return path
        }
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }

        if closed {
            let n = pts.count
            let cut = min(0.5, max(0, round * 0.5))
            func r(_ i: Int) -> CGFloat { sharp.contains(i % n) ? 0 : cut }
            // Entry and exit points of each softened corner.
            func entry(_ i: Int) -> CGPoint { lerp(pts[i % n], pts[(i + n - 1) % n], r(i)) }
            func exit(_ i: Int) -> CGPoint { lerp(pts[i % n], pts[(i + 1) % n], r(i)) }
            path.move(to: exit(0))
            for i in 1...n {
                path.addLine(to: entry(i))
                if r(i) > 0 { path.addQuadCurve(to: exit(i), control: pts[i % n]) }
            }
            path.closeSubpath()
        } else {
            path.move(to: pts[0])
            for i in 1..<(pts.count - 1) {
                path.addQuadCurve(to: mid(pts[i], pts[i + 1]), control: pts[i])
            }
            path.addLine(to: pts[pts.count - 1])
        }
        return path
    }

    /// A softly bowed quadrilateral: sides bulge outward by `bow` (the lighthouse tower,
    /// hulls, walls), so nothing looks ruled.
    static func bowedQuad(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, bow: CGFloat) -> Path {
        var path = Path()
        func ctrl(_ p: CGPoint, _ q: CGPoint) -> CGPoint {
            // Outward normal for a clockwise outline in y-down space (a top edge bows up).
            let dx = q.x - p.x, dy = q.y - p.y
            let len = max(0.0001, hypot(dx, dy))
            return CGPoint(x: (p.x + q.x) / 2 + dy / len * bow, y: (p.y + q.y) / 2 - dx / len * bow)
        }
        path.move(to: a)
        path.addQuadCurve(to: b, control: ctrl(a, b))
        path.addQuadCurve(to: c, control: ctrl(b, c))
        path.addQuadCurve(to: d, control: ctrl(c, d))
        path.addQuadCurve(to: a, control: ctrl(d, a))
        path.closeSubpath()
        return path
    }

    /// A slightly irregular disc (stars, lamp flares, round leaves).
    static func blob(center: CGPoint, radius: CGFloat, wobble: CGFloat = 0.12, seed: UInt64, segments: Int = 9) -> Path {
        var rng = SeededRandom(seed: seed)
        let pts = (0..<segments).map { i -> CGPoint in
            let a = Double(i) / Double(segments) * 2 * .pi
            let r = radius * (1 + rng.signed() * wobble)
            return CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
        }
        return .hand(pts, seed: seed)
    }

    /// A gently wavering horizontal line from x0 to x1 (wave crests, the wake).
    static func waver(from x0: CGFloat, to x1: CGFloat, y: CGFloat, amplitude: CGFloat, seed: UInt64, steps: Int = 6) -> Path {
        var rng = SeededRandom(seed: seed)
        let pts = (0...steps).map { i -> CGPoint in
            let t = CGFloat(i) / CGFloat(steps)
            return CGPoint(x: x0 + (x1 - x0) * t, y: y + (i == 0 || i == steps ? 0 : rng.signed() * amplitude))
        }
        return .hand(pts, seed: seed, closed: false)
    }
}

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
}

/// Points are written in world units relative to an anchor; this keeps piece definitions short.
@inline(__always) func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
