import SwiftUI

/// The lighthouse keeper on the lantern gallery. He never speaks (brief §1, after Lost in Play):
/// four poses carry the whole morning — dozing, standing, a big stretch, a wave to the ship.
/// Drawn a little larger than life so the poses read at phone size.
enum Keeper {
    enum Pose: Int, CaseIterable {
        case dozing, standing, stretching, waving
    }

    /// Where his feet are: on the gallery deck, sun side of the lantern.
    static let feet = CGPoint(x: -9.6, y: -103.4)

    static func pose(forReveal r: Double) -> Pose {
        switch r {
        case ..<0.66: .dozing
        case ..<0.76: .standing
        case ..<0.88: .stretching
        default: .waving
        }
    }

    static func painting(_ pose: Pose) -> Painting {
        var p = Painting()
        let f = feet
        let arm: CGFloat = 1.3
        switch pose {
        case .dozing:
            // Sitting against the lantern, chin down; only head and shoulders show over the rail.
            p.fill(.hand([f + pt(-2.6, 0), f + pt(-2.4, -5.6), f + pt(2.6, -6), f + pt(2.8, 0)], wobble: 0.1, seed: 1301, round: 0.6), .coat)
            p.fill(.blob(center: f + pt(-0.4, -7.6), radius: 1.9, wobble: 0.04, seed: 1302), .skin)
            p.fill(.hand([f + pt(-2.6, -8.2), f + pt(-1.4, -10.4), f + pt(1.4, -10), f + pt(1.8, -8.4)], wobble: 0.05, seed: 1303, round: 0.7), .stripe)
        case .standing, .stretching, .waving:
            let hip = f + pt(0, -5.4), neck = f + pt(0, -11.2)
            // Legs mostly hidden by the railing; the coat is a soft trapezoid.
            p.fill(.hand([hip + pt(-2.3, 0.8), neck + pt(-1.9, 0), neck + pt(1.9, 0), hip + pt(2.4, 0.8)], wobble: 0.1, seed: 1311, round: 0.5), .coat)
            p.line(Path { $0.move(to: hip + pt(-1, 0)); $0.addLine(to: f + pt(-1.2, 0)); $0.move(to: hip + pt(1, 0)); $0.addLine(to: f + pt(1.3, 0)) },
                   .coat, width: 1.5)
            var arms = Path()
            let shoulderL = neck + pt(-1.7, 0.8), shoulderR = neck + pt(1.7, 0.8)
            switch pose {
            case .standing:
                arms.move(to: shoulderL); arms.addLine(to: shoulderL + pt(-0.8, 5.2))
                arms.move(to: shoulderR); arms.addLine(to: shoulderR + pt(0.8, 5.2))
            case .stretching:
                arms.move(to: shoulderL); arms.addQuadCurve(to: shoulderL + pt(-3.4, -6.4), control: shoulderL + pt(-2.6, -2.2))
                arms.move(to: shoulderR); arms.addQuadCurve(to: shoulderR + pt(3.4, -6.4), control: shoulderR + pt(2.6, -2.2))
            default:
                // A wave toward the harbor with the near arm; the other hand on his hip.
                arms.move(to: shoulderL); arms.addQuadCurve(to: shoulderL + pt(-4.6, -5.6), control: shoulderL + pt(-4, -1))
                arms.move(to: shoulderR); arms.addQuadCurve(to: hip + pt(2.6, -0.6), control: shoulderR + pt(2.8, 2.2))
            }
            p.line(arms, .coat, width: arm)
            let tilt: CGFloat = pose == .stretching ? 0.5 : 0
            p.fill(.blob(center: neck + pt(tilt, -2), radius: 1.9, wobble: 0.04, seed: 1312), .skin)
            // A knitted cap: the one spot of colour on him.
            p.fill(.hand([neck + pt(-1.9 + tilt, -2.4), neck + pt(-1.1 + tilt, -4.8), neck + pt(1.2 + tilt, -4.6), neck + pt(2 + tilt, -2.2)],
                         wobble: 0.05, seed: 1313, round: 0.7), .stripe)
        }
        return p
    }
}
