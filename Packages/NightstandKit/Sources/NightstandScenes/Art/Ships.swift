import SwiftUI

/// Boats, drawn facing right (toward port) around their waterline centre.
enum ShipKind: Hashable {
    /// Tonight's ship.
    case voyager
    case sloop, fishing, schooner, rowboat, ferry
}

enum Ships {
    /// A hull: a gentle sheer line, raked bow, small transom.
    static func hull(length l: CGFloat, height h: CGFloat, seed: UInt64) -> Path {
        .hand([
            pt(-l / 2, -h * 0.9), pt(-l * 0.1, -h * 0.72), pt(l / 2 + h * 0.5, -h * 1.15),
            pt(l / 2 - h * 0.5, 0.6), pt(-l / 2 + h * 0.4, 0.8),
        ], wobble: 0.2, seed: seed, sharp: [0, 2], round: 0.5)
    }

    /// One boat. `lit` adds a single riding light at the masthead (gold), as real boats show at night.
    static func painting(_ kind: ShipKind, at w: CGPoint, scale s: CGFloat = 1, night: Bool, furled: Bool = false) -> Painting {
        var p = Painting()
        switch kind {
        case .voyager:
            // A little cutter-rigged trader: gaff main, jib to a bowsprit, a pennant.
            p.fill(.hand([pt(-1, -27), pt(-1, -5), pt(-13, -5.5), pt(-11, -21)], wobble: 0.25, seed: 71, sharp: [0, 1, 2]), .sail)
            p.fill(.hand([pt(0.6, -26), pt(15, -4.8), pt(0.6, -4.6)], wobble: 0.25, seed: 72, sharp: [0, 1, 2]), .sailShade)
            p.line(Path { $0.move(to: pt(0, -4)); $0.addLine(to: pt(0, -29)) }, .ironwork, width: 0.9)
            p.line(Path { $0.move(to: pt(13, -4.5)); $0.addLine(to: pt(20, -6)) }, .ironwork, width: 0.8)
            p.fill(.hand([pt(0, -29.2), pt(5, -28.4), pt(0, -27.4)], seed: 73, sharp: [0, 1, 2]), .stripe)
            p.fill(hull(length: 26, height: 4.6, seed: 74), .hull)
            if !night { p.fill(.hand([pt(-12.6, -3.6), pt(13.4, -4.6), pt(13.2, -3.6), pt(-12.6, -2.7)], seed: 75), .roofOchre) }
        case .sloop:
            if furled {
                p.fill(.hand([pt(0.4, -15), pt(1.6, -4.5), pt(-8, -4.4), pt(-7, -5.6)], wobble: 0.2, seed: 81, sharp: [0, 1]), .sailShade)
            } else {
                p.fill(.hand([pt(0, -17), pt(0, -4), pt(-9, -4.2)], wobble: 0.2, seed: 82, sharp: [0, 1, 2]), .sail)
                p.fill(.hand([pt(1, -15.5), pt(9, -3.8), pt(1, -3.8)], wobble: 0.2, seed: 83, sharp: [0, 1, 2]), .sailShade)
            }
            p.line(Path { $0.move(to: pt(0.5, -3)); $0.addLine(to: pt(0.5, -18)) }, .ironwork, width: 0.8)
            p.fill(hull(length: 16, height: 3.4, seed: 84), .hull)
        case .fishing:
            p.line(Path { $0.move(to: pt(4, -3)); $0.addLine(to: pt(4, -16)) }, .ironwork, width: 0.8)
            p.fill(.hand([pt(4.6, -15), pt(9, -6.5), pt(4.6, -6.5)], wobble: 0.2, seed: 91, sharp: [0, 1, 2]), .sail)
            p.fill(.hand([pt(-8, -10.6), pt(-1, -10.6), pt(-1, -3.5), pt(-8, -3.5)], wobble: 0.2, seed: 92, sharp: [0, 1, 2, 3]), .wall)
            p.fill(.hand([pt(-8.8, -10.4), pt(-0.2, -10.4), pt(-1.4, -12.2), pt(-7.6, -12.2)], seed: 93, sharp: [0, 1]), .roofSlate)
            p.fill(.hand([pt(-6.6, -9), pt(-4.6, -9), pt(-4.6, -7), pt(-6.6, -7)], seed: 94, sharp: [0, 1, 2, 3]), night ? .window : .ironwork)
            p.fill(hull(length: 20, height: 4.2, seed: 95), .hullRed)
        case .schooner:
            p.fill(.hand([pt(-7, -24), pt(-7, -5), pt(-17, -5.4), pt(-16, -19)], wobble: 0.25, seed: 101, sharp: [0, 1, 2]), .sail)
            p.fill(.hand([pt(4, -29), pt(4, -5), pt(-5.6, -5.2), pt(-5, -24)], wobble: 0.25, seed: 102, sharp: [0, 1, 2]), .sail)
            p.fill(.hand([pt(5, -27), pt(17, -5), pt(5, -5)], wobble: 0.25, seed: 103, sharp: [0, 1, 2]), .sailShade)
            p.line(Path { $0.move(to: pt(-6.5, -4)); $0.addLine(to: pt(-6.5, -25.5)) }, .ironwork, width: 0.9)
            p.line(Path { $0.move(to: pt(4.5, -4)); $0.addLine(to: pt(4.5, -31)) }, .ironwork, width: 0.9)
            p.line(Path { $0.move(to: pt(15, -5.2)); $0.addLine(to: pt(22, -7)) }, .ironwork, width: 0.8)
            p.fill(hull(length: 32, height: 5, seed: 104), .hull)
        case .rowboat:
            p.line(Path { $0.move(to: pt(-6, -3.6)); $0.addLine(to: pt(-9.5, 0.8)) }, .timber, width: 0.8)
            p.fill(.hand([pt(-5, -2.4), pt(5.6, -3), pt(3.8, 0.4), pt(-4, 0.5)], wobble: 0.15, seed: 111, sharp: [0, 1]), .timber)
            p.fill(.hand([pt(-4.6, -2.2), pt(5.1, -2.7), pt(4.8, -2), pt(-4.4, -1.6)], seed: 112), .wallShade)
        case .ferry:
            p.fill(.hand([pt(-9, -14.5), pt(-5, -14.5), pt(-5.4, -9), pt(-8.6, -9)], seed: 121, sharp: [0, 1, 2, 3]), .stripe)
            p.fill(.hand([pt(-9, -15.6), pt(-5, -15.6), pt(-5, -14.4), pt(-9, -14.4)], seed: 122, sharp: [0, 1, 2, 3]), .ironwork)
            p.fill(.hand([pt(-13, -9.4), pt(10, -9.4), pt(11, -4), pt(-13, -4)], wobble: 0.2, seed: 123, sharp: [0, 1, 2, 3]), .wall)
            p.fill(.hand([pt(-13.6, -9.2), pt(10.6, -9.2), pt(10, -10.6), pt(-13, -10.6)], seed: 124, sharp: [0, 1]), .roofSlate)
            var panes = Path()
            for i in 0..<5 {
                let x = -11 + CGFloat(i) * 4.4
                panes.addPath(.hand([pt(x, -8.2), pt(x + 2.4, -8.2), pt(x + 2.4, -6), pt(x, -6)], seed: 125 + UInt64(i), sharp: [0, 1, 2, 3]))
            }
            p.fill(panes, night ? .window : .ironwork)
            p.fill(hull(length: 30, height: 4.6, seed: 131), .hull)
            if !night { p.fill(.hand([pt(-14.6, -3.4), pt(15.4, -4.8), pt(15.1, -3.8), pt(-14.4, -2.5)], seed: 132), .wall) }
        }
        return p.scaled(s, about: .zero).offset(w.x, w.y)
    }

    /// The riding light's position for a boat (world units), so the light layer can glow it.
    static func lightPoint(_ kind: ShipKind, at w: CGPoint, scale s: CGFloat = 1) -> CGPoint? {
        let local: CGPoint? = switch kind {
        case .voyager: pt(0, -29.5)
        case .sloop: pt(0.5, -18.4)
        case .fishing: pt(4, -16.4)
        case .schooner: pt(4.5, -31.4)
        case .rowboat: nil
        case .ferry: pt(-7, -16.4)
        }
        guard let local else { return nil }
        return CGPoint(x: w.x + local.x * s, y: w.y + local.y * s)
    }
}
