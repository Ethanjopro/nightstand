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

    /// Adjacent pairs that must stay apart (≥1.3:1) and text that must stay legible (≥4.5:1).
    public static func report() -> String {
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

        let pairs: [(Step, Step, Double)] = [
            (cliff, sky, 1.3), (sea, sky, 1.3), (farSea, sky, 1.3), (sea, cliff, 1.3), (tower, sky, 1.3), (tower, cliff, 1.3),
            (tower, stripe, 1.3), (towerDark, sky, 1.3), (wall, cliff, 1.3), (roof, sky, 1.3), (window, wall, 1.3),
            (clock, sky, 4.5), (caption, sky, 4.5), (lamp, clock, 1.0),
        ]
        var lines = ["Night palette — contrast in colour / after StandBy red mode (target)"]
        for (a, b, target) in pairs {
            let colour = contrast(luminance(a.color), luminance(b.color))
            let red = contrast(redLuminance(a.color), redLuminance(b.color))
            let ok = red >= target ? "ok " : "LOW"
            let label = "\(a.name) vs \(b.name)".padding(toLength: 30, withPad: " ", startingAt: 0)
            lines.append("  \(ok) \(label)" + String(format: "%5.2f / %4.2f  (≥%.1f)", colour, red, target))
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
    public static func report(world: WorldSnapshot) -> String {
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
        let glows = art.glows.count + glowsWaiting.count
        return "Night painting at \(world.unlockedPieceIDs.count) pieces, \(world.shipsWaiting) waiting: "
            + "\(views) path views, \(elements) path elements, \(glows) glows"
    }
}
