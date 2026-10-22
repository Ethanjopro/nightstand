import SwiftUI
import NightstandCore

// The lighthouse mark: StandBy's first view (minimal presentation, a 28 pt circle — D-16), the
// Dynamic Island and accessory widgets. One colour, drawn with the foreground style hierarchy
// (.primary / .secondary) so the system can tint it; lit and dark differ in shape, not hue:
//   lit  — solid lantern and two rays of light,
//   dim  — short rays, softer,
//   dark — a hollow lantern, no rays, the tower stepped back to .secondary.

/// The tower, gallery, lantern and roof in a unit square, aspect-fit into any rect.
struct GlyphTower: Shape {
    /// Knock the lantern window out (lamp out).
    var hollowLantern: Bool

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let o = CGPoint(x: rect.midX - s / 2, y: rect.midY - s / 2)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * s, y: o.y + y * s) }
        var path = Path()
        // Tower, gently tapered with bowed sides.
        path.move(to: p(0.355, 0.9))
        path.addQuadCurve(to: p(0.405, 0.45), control: p(0.37, 0.67))
        path.addLine(to: p(0.595, 0.45))
        path.addQuadCurve(to: p(0.645, 0.9), control: p(0.63, 0.67))
        path.closeSubpath()
        // Ground: a low rounded rock under the tower.
        path.addRoundedRect(in: CGRect(origin: p(0.27, 0.88), size: CGSize(width: 0.46 * s, height: 0.07 * s)),
                            cornerSize: CGSize(width: 0.035 * s, height: 0.035 * s))
        // Gallery.
        path.addRoundedRect(in: CGRect(origin: p(0.36, 0.405), size: CGSize(width: 0.28 * s, height: 0.05 * s)),
                            cornerSize: CGSize(width: 0.012 * s, height: 0.012 * s))
        // Lantern room.
        path.addRect(CGRect(origin: p(0.425, 0.27), size: CGSize(width: 0.15 * s, height: 0.14 * s)))
        // Roof and finial.
        path.move(to: p(0.395, 0.28))
        path.addQuadCurve(to: p(0.5, 0.15), control: p(0.42, 0.17))
        path.addQuadCurve(to: p(0.605, 0.28), control: p(0.58, 0.17))
        path.closeSubpath()
        path.addEllipse(in: CGRect(origin: p(0.475, 0.105), size: CGSize(width: 0.05 * s, height: 0.05 * s)))
        if hollowLantern {
            // The lamp is out: the lantern becomes an empty window.
            return path.subtracting(Path(CGRect(origin: p(0.455, 0.295), size: CGSize(width: 0.09 * s, height: 0.09 * s))))
        }
        return path
    }
}

/// Two wedges of light either side of the lantern.
struct GlyphRays: Shape {
    /// 1 = full reach to the edge of the square.
    var reach: CGFloat

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let o = CGPoint(x: rect.midX - s / 2, y: rect.midY - s / 2)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * s, y: o.y + y * s) }
        let cy: CGFloat = 0.34
        let len = 0.36 * reach
        let half = 0.085 * reach + 0.02
        var path = Path()
        for side in [-1.0, 1.0] as [CGFloat] {
            let x0 = 0.5 + side * 0.095
            let x1 = 0.5 + side * (0.095 + len)
            path.move(to: p(x0, cy - 0.02))
            path.addLine(to: p(x1, cy - half))
            path.addQuadCurve(to: p(x1, cy + half), control: p(x1 + side * 0.02, cy))
            path.addLine(to: p(x0, cy + 0.02))
            path.closeSubpath()
        }
        return path
    }
}

struct LighthouseGlyphBody: View {
    let lamp: LampLevel

    var body: some View {
        ZStack {
            switch lamp {
            case .steady, .flicker:
                GlyphRays(reach: lamp == .steady ? 1 : 0.7)
                    .fill(lamp == .steady ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                GlyphTower(hollowLantern: false).fill(.primary)
            case .dim:
                GlyphRays(reach: 0.42).fill(.secondary)
                GlyphTower(hollowLantern: false).fill(.primary)
            case .dark:
                GlyphTower(hollowLantern: true).fill(.secondary)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(lamp == .dark ? Text("Lighthouse, lamp out") : Text("Lighthouse, lamp lit"))
    }
}
