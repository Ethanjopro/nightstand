import SwiftUI

/// A colour role. Pieces paint with roles; the palette of the hour turns them into colours.
enum Ink: Hashable {
    case cliff, cliffLedge, grass, rock, farHeadland, seaCrest
    case tower, towerShade, stripe, ironwork, glass, lampCore, lampGlow
    case window, beacon
    case wall, wallShade, blueWall, roofTerracotta, roofOchre, roofSlate, door, timber, stone, garden
    case hull, hullRed, sail, sailShade
    case coat, skin
    case bunting(Int)
    case ink
    /// The tower when its lamp is out: one step down, "barely visible".
    case towerDark
}

extension ScenePalette {
    func color(_ ink: Ink) -> Color {
        switch ink {
        case .cliff: cliff
        case .cliffLedge: cliffLedge
        case .grass: grass
        case .rock: rock
        case .farHeadland: farHeadland
        case .seaCrest: seaCrest
        case .tower: tower
        case .towerShade: towerShade
        case .stripe: stripe
        case .ironwork: ironwork
        case .glass: glass
        case .lampCore: lampCore
        case .lampGlow: lampGlow
        case .window: window
        case .beacon: beacon
        case .wall: wall
        case .wallShade: wallShade
        case .blueWall: blueWall
        case .roofTerracotta: roofTerracotta
        case .roofOchre: roofOchre
        case .roofSlate: roofSlate
        case .door: door
        case .timber: timber
        case .stone: stone
        case .garden: garden
        case .hull: hull
        case .hullRed: hullRed
        case .sail: sail
        case .sailShade: sailShade
        case .coat: coat
        case .skin: skin
        case .bunting(let i): bunting[i % bunting.count]
        case .ink: self.ink
        case .towerDark: isNight ? cliffLedge : towerShade
        }
    }
}

/// One filled shape in world units.
struct Mark {
    var path: Path
    var ink: Ink
    var opacity: Double = 1
}

/// An ordered list of marks — painter's algorithm, back to front. Consecutive marks with the
/// same ink are merged into one path when drawn, which keeps the view tree small enough for
/// widget and Live Activity archives.
struct Painting {
    private(set) var marks: [Mark] = []

    /// Our one detail stroke weight, in world units (brief §1: one weight, small details only).
    static let line: CGFloat = 1.5

    mutating func fill(_ path: Path, _ ink: Ink, opacity: Double = 1) {
        marks.append(Mark(path: path, ink: ink, opacity: opacity))
    }

    /// A round-capped line, converted to a fill so it scales with the world.
    mutating func line(_ path: Path, _ ink: Ink, width: CGFloat = Painting.line, opacity: Double = 1) {
        marks.append(Mark(path: path.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)),
                          ink: ink, opacity: opacity))
    }

    mutating func append(_ other: Painting) { marks += other.marks }

    /// Moves everything by (dx, dy) world units.
    func offset(_ dx: CGFloat, _ dy: CGFloat) -> Painting {
        var p = Painting()
        let t = CGAffineTransform(translationX: dx, y: dy)
        p.marks = marks.map { Mark(path: $0.path.applying(t), ink: $0.ink, opacity: $0.opacity) }
        return p
    }

    /// Scales about `anchor` (world units).
    func scaled(_ s: CGFloat, about anchor: CGPoint) -> Painting {
        var p = Painting()
        let t = CGAffineTransform(translationX: -anchor.x, y: -anchor.y)
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: anchor.x, y: anchor.y))
        p.marks = marks.map { Mark(path: $0.path.applying(t), ink: $0.ink, opacity: $0.opacity) }
        return p
    }

    /// Mirror left↔right about x = `axis`.
    func mirrored(about axis: CGFloat) -> Painting {
        var p = Painting()
        let t = CGAffineTransform(translationX: axis, y: 0).scaledBy(x: -1, y: 1).translatedBy(x: -axis, y: 0)
        p.marks = marks.map { Mark(path: $0.path.applying(t), ink: $0.ink, opacity: $0.opacity) }
        return p
    }

    /// Consecutive same-ink marks merged.
    var runs: [Mark] {
        var out: [Mark] = []
        for m in marks {
            if let last = out.last, last.ink == m.ink, last.opacity == m.opacity {
                var merged = last.path
                merged.addPath(m.path)
                out[out.count - 1].path = merged
            } else {
                out.append(m)
            }
        }
        return out
    }
}

/// Draws a painting through a camera.
struct PaintingView: View {
    let runs: [Mark]
    let palette: ScenePalette
    let camera: SceneCamera

    init(_ painting: Painting, palette: ScenePalette, camera: SceneCamera) {
        self.runs = painting.runs
        self.palette = palette
        self.camera = camera
    }

    var body: some View {
        let t = camera.transform
        ZStack(alignment: .topLeading) {
            ForEach(runs.indices, id: \.self) { i in
                runs[i].path.applying(t)
                    .fill(palette.color(runs[i].ink))
                    .opacity(runs[i].opacity)
            }
        }
        .frame(width: camera.size.width, height: camera.size.height, alignment: .topLeading)
    }
}
