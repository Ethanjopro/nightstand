import SwiftUI
import NightstandCore

/// The lighthouse: a slightly bowed, tapering tower with two uneven bands, a gallery, a lantern
/// room and a bell roof. One solid silhouette that still reads at 60 pt tall (brief §1).
enum Lighthouse {
    static let tower: Path = .bowedQuad(pt(-8.6, -100), pt(8.6, -100), pt(13.6, Geo.plateau + 0.6), pt(-13.6, Geo.plateau + 0.6), bow: 0.9)

    /// The sun-facing side is lit; a sliver on the right is in shade, which gives the tower volume
    /// without a gradient.
    static let shade: Path = {
        let cut = Path.hand([pt(4.2, -101), pt(20, -101), pt(20, -39), pt(6.8, -39)], seed: 61, sharp: [0, 1, 2, 3])
        return tower.intersection(cut)
    }()

    /// Two bands of different heights, each a hair off level.
    static let stripes: Path = {
        var bands = Path()
        bands.addPath(.hand([pt(-20, -55.2), pt(20, -56.4), pt(20, -66.2), pt(-20, -65.4)], seed: 62, sharp: [0, 1, 2, 3]))
        bands.addPath(.hand([pt(-20, -80.4), pt(20, -79.8), pt(20, -88.2), pt(-20, -88.8)], seed: 63, sharp: [0, 1, 2, 3]))
        return tower.intersection(bands)
    }()

    static let door: Path = {
        var p = Path()
        p.move(to: pt(-3.1, Geo.plateau + 0.5))
        p.addLine(to: pt(-3.1, -45.5))
        p.addQuadCurve(to: pt(3.1, -45.5), control: pt(0, -50.6))
        p.addLine(to: pt(3.1, Geo.plateau + 0.5))
        p.closeSubpath()
        return p
    }()

    static let window: Path = .hand([pt(-1.6, -75.5), pt(1.6, -75.5), pt(1.6, -70.5), pt(-1.6, -70.5)], seed: 64, sharp: [0, 1, 2, 3])

    static let galleryDeck: Path = .hand([pt(-14.5, -100.2), pt(14.5, -100.2), pt(13.6, -103.2), pt(-13.6, -103.2)], seed: 65, sharp: [0, 1, 2, 3])

    /// Railing: posts and a top rail, as one line path.
    static let railing: Path = {
        var p = Path()
        for x in stride(from: -12.6, through: 12.6, by: 4.2) {
            p.move(to: pt(x, -103)); p.addLine(to: pt(x, -107.6))
        }
        p.move(to: pt(-13.2, -107.8)); p.addLine(to: pt(13.2, -107.8))
        return p
    }()

    static let lanternFrame: Path = .hand([pt(-7, -103), pt(7, -103), pt(7, -121.2), pt(-7, -121.2)], seed: 66, sharp: [0, 1, 2, 3])
    static let glass: Path = .hand([pt(-5.4, -104.4), pt(5.4, -104.4), pt(5.4, -119.6), pt(-5.4, -119.6)], seed: 67, sharp: [0, 1, 2, 3])
    /// The right-hand pane: a flickering flame gutters on one side.
    static let glassRight: Path = .hand([pt(0.3, -104.4), pt(5.4, -104.4), pt(5.4, -119.6), pt(0.3, -119.6)], seed: 69, sharp: [0, 1, 2, 3])
    static let mullion: Path = {
        var p = Path()
        p.move(to: pt(0, -104.4)); p.addLine(to: pt(0, -119.6))
        return p
    }()

    static let roof: Path = {
        var p = Path()
        p.move(to: pt(-9.8, -120.6))
        p.addQuadCurve(to: pt(0, -133), control: pt(-7.4, -131))
        p.addQuadCurve(to: pt(9.8, -120.6), control: pt(7.4, -131))
        p.closeSubpath()
        return p
    }()

    static let finial: Path = {
        var p = Path.blob(center: pt(0, -135.2), radius: 1.9, wobble: 0.05, seed: 68)
        p.addPath(Path(CGRect(x: -0.55, y: -140, width: 1.1, height: 5)))
        return p
    }()

    /// The painting for a lamp level. The glass carries the level (bright, one amber pane, both
    /// amber, dark); the beam and halo are drawn beneath by `LampLight`.
    static func painting(lamp: LampLevel, palette: ScenePalette) -> Painting {
        var p = Painting()
        let dark = lamp == .dark && palette.isNight
        p.fill(tower, dark ? .towerDark : .tower)
        if !dark { p.fill(shade, .towerShade) }
        p.fill(stripes, dark ? .cliffLedge : .stripe)
        p.fill(door, palette.isNight ? .rock : .door)
        p.fill(window, palette.windowLit && !dark ? .window : .ironwork)
        p.fill(galleryDeck, .ironwork)
        p.line(railing, .ironwork, width: 1.1)
        p.fill(lanternFrame, .ironwork)
        let lit = (palette.isNight || palette.windowLit) && lamp != .dark
        // Steady: bright glass. Flicker: one pane gutters warmer. Dim: the whole flame burns low.
        p.fill(glass, lit ? (lamp == .dim ? .lampLow : .lampCore) : (palette.isNight ? .rock : .glass))
        if lit && lamp == .flicker { p.fill(glassRight, .lampLow) }
        p.line(mullion, .ironwork, width: 1.0)
        p.fill(roof, .ironwork)
        p.fill(finial, .ironwork)
        return p
    }
}
