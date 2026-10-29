import SwiftUI

/// A colour role. Pieces paint with roles; the palette of the hour turns them into colours.
enum Ink: Hashable {
    case cliff, cliffLedge, grass, rock, farHeadland, seaCrest
    case tower, towerShade, stripe, ironwork, glass, lampCore, lampGlow
    /// Lantern glass when the lamp burns low (dim), or the guttering pane of a flicker.
    case lampLow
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
        case .lampLow: lampLow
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
        // Lamp out: the tower steps back into the land's silhouette, still clear of the sky.
        case .towerDark: isNight ? Color(hex: 0x6E525C) : towerShade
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
}

/// Draws a painting through a camera.
struct PaintingView: View {
    /// Already coloured and merged. Each mark joins the latest earlier run of the same colour,
    /// provided nothing drawn in between overlaps it — painter's order is unchanged where it
    /// matters, and every window pane, wall and roof of one colour becomes one view. That keeps
    /// the town stage small enough for a Live Activity archive.
    let runs: [(path: Path, color: Color, opacity: Double)]
    let camera: SceneCamera

    init(_ painting: Painting, palette: ScenePalette, camera: SceneCamera) {
        var runs: [(path: Path, color: Color, opacity: Double, bounds: CGRect)] = []
        for m in painting.marks {
            let c = palette.color(m.ink)
            let box = m.path.boundingRect
            var target: Int?
            for i in stride(from: runs.count - 1, through: 0, by: -1) {
                if runs[i].color == c && runs[i].opacity == m.opacity { target = i; break }
                if runs[i].bounds.intersects(box) { break }
            }
            if let i = target {
                runs[i].path.addPath(m.path)
                runs[i].bounds = runs[i].bounds.union(box)
            } else {
                runs.append((m.path, c, m.opacity, box))
            }
        }
        self.runs = runs.map { ($0.path, $0.color, $0.opacity) }
        self.camera = camera
    }

    var body: some View {
        let t = camera.transform
        ZStack(alignment: .topLeading) {
            ForEach(runs.indices, id: \.self) { i in
                runs[i].path.applying(t)
                    .fill(runs[i].color)
                    .opacity(runs[i].opacity)
            }
        }
        .frame(width: camera.size.width, height: camera.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}
