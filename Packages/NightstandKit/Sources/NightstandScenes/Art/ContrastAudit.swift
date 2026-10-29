import SwiftUI
import NightstandCore

/// Checks the night palette the way StandBy's red night mode sees it: hue is thrown away, grey
/// value (Rec. 709 luma of the sRGB value) becomes red. Mirrors `standByNightMode()`, which is
/// `grayscale(1)` then `colorMultiply(1, 0.13, 0.08)`. SceneRenderer prints this report.
public enum NightContrastAudit {
    struct Step {
        let name: String
        let color: Color
    }

    /// One measured pair: in colour, and after StandBy's red night mode (which is what is judged).
    public struct Check: Sendable, Hashable {
        public let name: String
        public let colourRatio: Double
        public let redRatio: Double
        public let target: Double
        public var passes: Bool { redRatio >= target }
    }

    /// Adjacent pairs that must stay apart (≥1.3:1) and text that must stay legible (≥4.5:1).
    public static func checks() -> [Check] {
        let p = ScenePalette.night
        let sky = Step(name: "sky", color: p.sky[0])
        let cliff = Step(name: "cliff", color: p.cliff)
        let sea = Step(name: "sea", color: p.sea[1])
        let farSea = Step(name: "far sea", color: p.sea[0])
        let tower = Step(name: "tower", color: p.tower)
        let stripe = Step(name: "stripe", color: p.stripe)
        let wall = Step(name: "walls", color: p.wall)
        let roof = Step(name: "roofs", color: p.roofTerracotta)
        let towerDark = Step(name: "tower (lamp out)", color: p.color(.towerDark))
        let window = Step(name: "lit window", color: p.window)
        let clock = Step(name: "clock", color: p.ink)
        let caption = Step(name: "caption", color: p.inkSoft)
        let lamp = Step(name: "lamp core", color: p.lampCore)
        let lampLow = Step(name: "lamp low", color: p.lampLow)
        let ironwork = Step(name: "ironwork", color: p.ironwork)

        let pairs: [(Step, Step, Double)] = [
            (cliff, sky, 1.3), (sea, sky, 1.3), (farSea, sky, 1.3), (sea, cliff, 1.3), (tower, sky, 1.3), (tower, cliff, 1.3),
            (tower, stripe, 1.3), (towerDark, sky, 1.3), (wall, cliff, 1.3), (roof, sky, 1.3), (window, wall, 1.3),
            (clock, sky, 4.5), (caption, sky, 4.5), (lamp, clock, 1.0),
            // A low lamp must read as lower than a steady one, and still as lit against the lantern.
            (lamp, lampLow, 1.3), (lampLow, ironwork, 1.3),
        ]
        return pairs.map { a, b, target in
            Check(name: "\(a.name) vs \(b.name)",
                  colourRatio: contrast(luminance(a.color), luminance(b.color)),
                  redRatio: contrast(redLuminance(a.color), redLuminance(b.color)),
                  target: target)
        }
    }

    /// The printable report SceneRenderer shows.
    public static func report() -> String {
        var lines = ["Night palette — contrast in colour / after StandBy red mode (target)"]
        for check in checks() {
            let label = check.name.padding(toLength: 30, withPad: " ", startingAt: 0)
            lines.append("  \(check.passes ? "ok " : "LOW") \(label)"
                         + String(format: "%5.2f / %4.2f  (≥%.1f)", check.colourRatio, check.redRatio, check.target))
        }
        return lines.joined(separator: "\n")
    }

    static func rgb(_ c: Color) -> (Double, Double, Double) {
        let r = c.resolve(in: EnvironmentValues())
        func gamma(_ v: Float) -> Double {
            // Resolved components are linear; return sRGB-encoded values.
            let x = Double(v)
            return x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
        }
        return (gamma(r.linearRed), gamma(r.linearGreen), gamma(r.linearBlue))
    }

    static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }

    static func luminance(_ c: Color) -> Double {
        let (r, g, b) = rgb(c)
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// Luminance after grayscale(1) + colorMultiply(1, 0.13, 0.08).
    static func redLuminance(_ c: Color) -> Double {
        let (r, g, b) = rgb(c)
        let grey = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return 0.2126 * linear(grey) + 0.7152 * linear(grey * 0.13) + 0.0722 * linear(grey * 0.08)
    }

    static func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
}

/// How heavy the night painting is for a Live Activity archive: the number of drawn views
/// (merged runs) and path elements at the busiest stage.
public enum NightComplexityAudit {
    public struct Counts: Sendable, Hashable {
        public let pathViews: Int
        public let pathElements: Int
        public let glows: Int
    }

    public static func counts(world: WorldSnapshot) -> Counts {
        let palette = ScenePalette.night
        let cam = SceneCamera.night(CGSize(width: 374, height: 160))
        let art = WorldArt(world: world, palette: palette)
        let (waiting, glowsWaiting) = WorldArt.waiting(count: world.shipsWaiting, night: true)
        let layers = [NightCanvas.far(waiting: waiting), art.cove, art.back, art.land,
                      Lighthouse.painting(lamp: .steady, palette: palette), art.harbor,
                      Ships.painting(.voyager, at: Geo.berth, night: true), art.front]
        var views = 0, elements = 0
        for layer in layers {
            let runs = PaintingView(layer, palette: palette, camera: cam).runs
            views += runs.count
            for run in runs { run.path.forEach { _ in elements += 1 } }
        }
        return Counts(pathViews: views, pathElements: elements, glows: art.glows.count + glowsWaiting.count)
    }

    public static func report(world: WorldSnapshot) -> String {
        let c = counts(world: world)
        return "Night painting at \(world.unlockedPieceIDs.count) pieces, \(world.shipsWaiting) waiting: "
            + "\(c.pathViews) path views, \(c.pathElements) path elements, \(c.glows) glows"
    }
}
