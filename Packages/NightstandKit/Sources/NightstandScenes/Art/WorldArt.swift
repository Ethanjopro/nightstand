import SwiftUI
import NightstandCore

/// Composes the Lighthouse world for a snapshot: which pieces are drawn, where, and in what
/// order. Night, morning and diorama all paint from here, so every growth stage is composed once.
///
/// Placement rule: each stage fills a different zone, so the picture is balanced at every
/// stage instead of filling up from one side —
///   ships   → the cove beneath the cliff,
///   harbor  → the cliff's foot (pier, boathouse, breakwater and its light),
///   village → the plateau beside the lighthouse and the path down the face,
///   town    → the terrace, the quay, the hill behind, and the sky over it (kites).
///
/// Light rule: lamp gold (`lampCore`, `lampGlow`) belongs to the lantern. Every pane, street lamp,
/// pier lamp and riding light paints and glows in `.window`, one step lower, so the town never
/// outshines the lamp (brief §2a).
struct WorldArt {
    var back = Painting()      // hill and the buildings standing on it
    var cove = Painting()      // boats at anchor (behind the harbor works)
    var land = Painting()      // cliff, path, village, town on the cliff
    var harbor = Painting()    // pier and what is moored to it
    var front = Painting()     // breakwater, beacon, foreground rocks
    var sky = Painting()       // kites
    var glows: [GlowSpot] = []

    /// - Parameters:
    ///   - hidden: pieces to leave out (this morning's new pieces, drawn separately with an entrance).
    ///   - base: false draws only the pieces, without the land itself.
    init(world: WorldSnapshot, palette: ScenePalette, excluding hidden: Set<String> = [], base: Bool = true) {
        let night = palette.isNight
        func has(_ id: String) -> Bool { world.has(id) && !hidden.contains(id) }

        // MARK: Back hill (town pieces seen over the village roofs)
        if base { back.fill(Geo.hill, .grass) }
        if has("town.chapel") {
            back.append(Buildings.house(.init(x0: 41, x1: 57, ground: -45.4, wall: 8.6, roof: 5.6, wallInk: .wall, roofInk: .roofSlate,
                                              windows: [50], seed: 301), night: night))
            back.fill(.hand([pt(35.6, -44.8), pt(35.9, -63), pt(41.7, -63), pt(42, -44.8)], wobble: 0.2, seed: 302, sharp: [0, 1, 2, 3]), .wall)
            back.fill(.hand([pt(35, -62.6), pt(38.8, -75), pt(42.6, -62.6)], wobble: 0.15, seed: 303, sharp: [0, 1, 2]), .roofSlate)
            back.fill(.hand([pt(37.7, -57.6), pt(39.9, -57.6), pt(39.9, -53.4), pt(37.7, -53.4)], seed: 304, sharp: [0, 1, 2, 3]), .window)
        }
        if has("village.windmill") {
            back.fill(.hand([pt(84, -50), pt(87, -71), pt(93, -71), pt(96, -50)], wobble: 0.25, seed: 311, sharp: [0, 3]), .wall)
            back.fill(.hand([pt(86, -70.4), pt(90, -76.4), pt(94, -70.4)], wobble: 0.15, seed: 312, sharp: [1]), .roofTerracotta)
            back.fill(.hand([pt(88.6, -50.2), pt(88.6, -54.4), pt(91.4, -54.4), pt(91.4, -50.2)], seed: 313, sharp: [0, 1, 2, 3]),
                      night ? .wallShade : .door)
            back.fill(.hand([pt(89, -63.6), pt(91.1, -63.6), pt(91.1, -61), pt(89, -61)], seed: 314, sharp: [0, 1, 2, 3]), .window)
            // Four sails, caught mid-turn (a fixed angle — the windmill never spins at night).
            let hub = pt(90, -72.6)
            var sails = Path()
            for k in 0..<4 {
                let a = Double(k) * .pi / 2 + 0.38
                let dir = CGPoint(x: cos(a), y: sin(a)), nrm = CGPoint(x: -sin(a), y: cos(a))
                func at(_ r: CGFloat, _ w: CGFloat) -> CGPoint { pt(hub.x + dir.x * r + nrm.x * w, hub.y + dir.y * r + nrm.y * w) }
                sails.addPath(.hand([at(2.5, 0), at(13.4, 0.2), at(13.4, 3.3), at(4, 3)], seed: 315 + UInt64(k), sharp: [0, 1, 2, 3]))
            }
            back.fill(sails, .sail)
            back.fill(.blob(center: hub, radius: 1.3, wobble: 0.05, seed: 319), .ironwork)
        }
        if has("town.clocktower") {
            back.fill(.hand([pt(62, -48), pt(62.5, -80), pt(69.5, -80), pt(70, -48)], wobble: 0.2, seed: 321, sharp: [0, 1, 2, 3]), .stone)
            back.fill(.hand([pt(61.4, -79.6), pt(66, -88), pt(70.6, -79.6)], wobble: 0.15, seed: 322, sharp: [0, 1, 2]), .roofSlate)
            back.fill(.blob(center: pt(66, -73.6), radius: 2.3, wobble: 0.04, seed: 323), night ? .window : .wall)
            back.fill(.hand([pt(65, -61), pt(67, -61), pt(67, -57.8), pt(65, -57.8)], seed: 324, sharp: [0, 1, 2, 3]), .window)
        }

        // MARK: The cove — boats at anchor (stage: ships)
        if has("ship.schooner") { cove.append(Ships.painting(.schooner, at: pt(-216, 11), scale: 0.72, night: night, furled: false)) }
        if has("ship.sloop") { cove.append(Ships.painting(.sloop, at: pt(-196, 16), scale: 0.8, night: night)) }
        if has("ship.fishing") { cove.append(Ships.painting(.fishing, at: pt(-214, 38), scale: 0.92, night: night)) }
        for (kind, at, s) in [(ShipKind.schooner, pt(-216, 11), 0.72), (.sloop, pt(-196, 16), 0.8), (.fishing, pt(-214, 38), 0.92)] {
            let id = kind == .schooner ? "ship.schooner" : kind == .sloop ? "ship.sloop" : "ship.fishing"
            if night, has(id), let l = Ships.lightPoint(kind, at: at, scale: s) { glows.append(GlowSpot(point: l, radius: 2.2, ink: .window)) }
        }

        // MARK: Land
        if base {
            land.fill(Geo.land, .cliff)
            land.fill(Geo.ledges, .cliffLedge)
            if !night { land.fill(Geo.turf, .grass) }
        }
        if has("village.path") {
            let path = Path.hand([pt(-16, -40.4), pt(-25, -30), pt(-20.5, -24), pt(-29, -11.4)], seed: 331, closed: false)
            land.line(path, .stone, width: 1.4)
            land.line(.hand([pt(-58, -9.6), pt(-60.6, 2), pt(-56, 9), pt(-64, 21.6)], seed: 332, closed: false), .stone, width: 1.4)
        }
        // Terrace: the inn and the market square.
        if has("town.inn") {
            land.append(Buildings.house(.init(x0: -58, x1: -43, ground: Geo.terrace + 0.3, wall: 13, roof: 6, wallInk: .wall, roofInk: .roofTerracotta,
                                              door: -50.5, windows: [-54.2, -46.8], chimney: (-46, 0.2), seed: 341), night: night))
            land.line(Path { $0.move(to: pt(-43, -19)); $0.addLine(to: pt(-39.6, -19)) }, .ironwork, width: 0.8)
            land.fill(.blob(center: pt(-39.6, -16.8), radius: 1.5, wobble: 0.05, seed: 342), .window)
            if night { glows.append(GlowSpot(point: pt(-39.6, -16.8), radius: 5, ink: .window)) }
        }
        if has("town.square") {
            for (i, x) in [CGFloat(-39), -33.2].enumerated() {
                let s = UInt64(350 + i * 4)
                land.line(Path { $0.move(to: pt(x - 2.4, -10)); $0.addLine(to: pt(x - 2.4, -15)); $0.move(to: pt(x + 2.4, -10)); $0.addLine(to: pt(x + 2.4, -15)) },
                          .timber, width: 0.8)
                land.fill(.hand([pt(x - 3.4, -14.6), pt(x, -17.4), pt(x + 3.4, -14.6)], seed: s, sharp: [0, 1, 2]), i == 0 ? .stripe : .roofOchre)
                land.fill(.hand([pt(x - 2.2, -10), pt(x - 2.2, -12), pt(x + 2.2, -12), pt(x + 2.2, -10)], seed: s + 1, sharp: [0, 1, 2, 3]), .garden)
            }
        }
        // Quay: boathouse and the fishermen's row.
        if has("harbor.boathouse") {
            land.append(Buildings.house(.init(x0: -121, x1: -103, ground: Geo.quay + 0.3, wall: 10, roof: 6.5, wallInk: .timber, roofInk: .roofSlate,
                                              seed: 361), night: night))
            land.fill(.hand([pt(-116, Geo.quay + 0.4), pt(-116, 15.4), pt(-108, 15.4), pt(-108, Geo.quay + 0.4)], seed: 362, sharp: [0, 1, 2, 3]),
                      night ? .wallShade : .roofSlate)
            land.fill(.hand([pt(-113.2, 13), pt(-110.8, 13), pt(-110.8, 10.8), pt(-113.2, 10.8)], seed: 363, sharp: [0, 1, 2, 3]), .window)
        }
        if has("town.row") {
            let roofs: [Ink] = [.roofSlate, .roofTerracotta, .roofSlate, .roofOchre]
            let walls: [Ink] = [.wall, .blueWall, .wall, .wallShade]
            for i in 0..<4 {
                let x0 = -98 + CGFloat(i) * 7.6
                let h: CGFloat = [11, 12.6, 10.4, 12][i]
                land.append(Buildings.house(.init(x0: x0, x1: x0 + 7, ground: Geo.quay + 0.3, wall: h, roof: 4.2,
                                                  wallInk: walls[i], roofInk: roofs[i], windows: [x0 + 3.5], seed: 370 + UInt64(i) * 7), night: night))
            }
        }
        // Plateau: the village.
        if has("village.cottage.blue") {
            land.append(Buildings.house(.init(x0: 18, x1: 33, ground: Geo.plateau + 0.3, wall: 8.6, roof: 6.2, wallInk: .blueWall, roofInk: .roofTerracotta,
                                              door: 22.4, windows: [28.6], chimney: (29.6, 0), seed: 401), night: night))
        }
        if has("village.garden") {
            var rows = Path()
            for i in 0..<3 {
                let x = 38.4 + CGFloat(i) * 4.1
                rows.addPath(.blob(center: pt(x, -41.4), radius: 1.9, wobble: 0.2, seed: 410 + UInt64(i), segments: 7))
            }
            land.fill(rows, .garden)
            land.line(.hand([pt(35.8, -40.2), pt(49.4, -40.4)], seed: 414, closed: false), .timber, width: 0.8)
            land.line(Path { $0.move(to: pt(36, -40)); $0.addLine(to: pt(36, -43.6)); $0.move(to: pt(49, -40)); $0.addLine(to: pt(49, -43.6)) }, .timber, width: 0.8)
        }
        if has("village.cottage.red") {
            land.append(Buildings.house(.init(x0: 52, x1: 66, ground: Geo.plateau + 0.2, wall: 8.4, roof: 5.8, wallInk: .wall, roofInk: .roofOchre,
                                              door: 59, doorInk: .door, windows: [55.2, 62.8], seed: 421), night: night))
        }
        if has("village.cottage.chimney") {
            land.append(Buildings.house(.init(x0: 69.5, x1: 83.5, ground: Geo.plateau - 0.4, wall: 9.4, roof: 6.4, wallInk: .wall, roofInk: .roofTerracotta,
                                              door: 73.6, windows: [79.4], chimney: (80.4, 1.6), seed: 431), night: night))
        }
        if has("flourish.bunting") {
            var string = Path()
            string.move(to: pt(25.5, -54.6)); string.addQuadCurve(to: pt(59, -53.6), control: pt(42, -47.4))
            string.move(to: pt(59, -53.6)); string.addQuadCurve(to: pt(76.5, -55.4), control: pt(68, -50.6))
            land.line(string, .ironwork, width: 0.6)
            var i = 0
            for (a, b, c) in [(pt(25.5, -54.6), pt(59, -53.6), pt(42, -47.4)), (pt(59, -53.6), pt(76.5, -55.4), pt(68, -50.6))] {
                for t in stride(from: CGFloat(0.14), through: 0.9, by: 0.15) {
                    let x = (1 - t) * (1 - t) * a.x + 2 * (1 - t) * t * c.x + t * t * b.x
                    let y = (1 - t) * (1 - t) * a.y + 2 * (1 - t) * t * c.y + t * t * b.y
                    land.fill(.hand([pt(x - 1.1, y), pt(x + 1.1, y), pt(x, y + 2.6)], seed: 440 + UInt64(i), sharp: [0, 1, 2]), .bunting(i))
                    i += 1
                }
            }
        }
        if has("town.lanes") {
            for (i, base) in [pt(12.4, -40), pt(50.6, -40), pt(67.6, -40.2), pt(-31.4, -10), pt(-63, 22)].enumerated() {
                land.line(Path { $0.move(to: base); $0.addLine(to: pt(base.x, base.y - 7)) }, .ironwork, width: 0.7)
                land.fill(.blob(center: pt(base.x, base.y - 7.6), radius: 1.1, wobble: 0.05, seed: 460 + UInt64(i)), .window)
                if night { glows.append(GlowSpot(point: pt(base.x, base.y - 7.6), radius: 4.2, ink: .window)) }
            }
        }

        // MARK: Harbor
        if has("harbor.pier") {
            var posts = Path()
            for x in stride(from: Geo.pierEnd + 2, through: Geo.pierRoot, by: 9.5) {
                posts.move(to: pt(x, Geo.pierDeck)); posts.addLine(to: pt(x + 0.3, Geo.pierDeck + 8.6))
            }
            harbor.line(posts, .timber, width: 1.2)
            harbor.fill(.hand([pt(Geo.pierEnd, Geo.pierDeck - 1.4), pt(Geo.pierRoot, Geo.pierDeck - 1.6), pt(Geo.pierRoot, Geo.pierDeck + 1), pt(Geo.pierEnd, Geo.pierDeck + 1.2)],
                              wobble: 0.2, seed: 501, sharp: [0, 1, 2, 3]), .timber)
        }
        if has("harbor.lamps") {
            for (i, x) in [Geo.pierEnd + 4, -160, -136].enumerated() {
                harbor.line(Path { $0.move(to: pt(x, Geo.pierDeck - 1.4)); $0.addLine(to: pt(x, Geo.pierDeck - 11)) }, .ironwork, width: 0.8)
                harbor.fill(.blob(center: pt(x, Geo.pierDeck - 11.8), radius: 1.3, wobble: 0.05, seed: 510 + UInt64(i)), .window)
                if night { glows.append(GlowSpot(point: pt(x, Geo.pierDeck - 11.8), radius: 5, ink: .window)) }
            }
        }
        if has("ship.rowboat") { harbor.append(Ships.painting(.rowboat, at: pt(-134, 27.4), scale: 1, night: night)) }
        if has("ship.ferry") {
            harbor.append(Ships.painting(.ferry, at: pt(-158, 41.6), scale: 0.92, night: night))
        }

        // MARK: Front
        if has("harbor.breakwater") {
            // One low wall of dressed stone, its top a little uneven, with a few joints.
            let y = Geo.breakwaterY, x0 = Geo.pierRoot - 4, x1 = Geo.breakwaterEnd
            var top: [CGPoint] = []
            var rng = SeededRandom(seed: 601)
            for k in 0...9 {
                let x = x0 + (x1 - x0) * CGFloat(k) / 9
                top.append(pt(x, y - 5.2 - rng.unit() * 0.9))
            }
            front.fill(.hand([pt(x0 + 2, y + 2)] + top + [pt(x1 - 1, y + 2)], wobble: 0.2, seed: 602, round: 0.3), .stone)
            var joints = Path()
            for k in 1..<9 {
                let x = x0 + (x1 - x0) * (CGFloat(k) + rng.signed() * 0.2) / 9
                joints.move(to: pt(x, y - 4)); joints.addLine(to: pt(x + 0.3, y + 0.6))
            }
            front.line(joints, .cliffLedge, width: 0.7)
        }
        if has("harbor.beacon") {
            let bx = Geo.breakwaterEnd - 3
            // At night the little tower is a dark silhouette against the sea, like the hulls, so its
            // green light reads above it and only the lighthouse stands out as a lit tower.
            front.fill(.hand([pt(bx - 3.6, Geo.breakwaterY + 1.4), pt(bx - 2.6, 33), pt(bx + 2.6, 33), pt(bx + 3.6, Geo.breakwaterY + 1.4)],
                             wobble: 0.15, seed: 621, sharp: [0, 3]), night ? .rock : .tower)
            front.fill(.hand([pt(bx - 2.2, 33.4), pt(bx - 2.2, 29.4), pt(bx + 2.2, 29.4), pt(bx + 2.2, 33.4)], seed: 622, sharp: [0, 1, 2, 3]), .beacon)
            front.fill(.hand([pt(bx - 3, 29.6), pt(bx, 26.6), pt(bx + 3, 29.6)], seed: 623, sharp: [0, 1, 2]), .ironwork)
            front.fill(.hand([pt(bx - 2.9, 40), pt(bx + 3.2, 40.3), pt(bx + 3.3, 37.4), pt(bx - 2.7, 37.2)], seed: 624, sharp: [0, 1, 2, 3]), .stripe)
            if night || palette.windowLit { glows.append(GlowSpot(point: pt(bx, 31.4), radius: 6, ink: .beacon)) }
        }
        if base { front.fill(Geo.foreRocks, .rock) }

        // MARK: Sky
        if has("flourish.kites") && !night {
            for (i, k) in [(pt(38, -112), pt(44, -42)), (pt(84, -100), pt(80, -42))].enumerated() {
                let (c, anchor) = k
                sky.line(.hand([pt(c.x, c.y + 4.8), pt((c.x + anchor.x) / 2 + 4, (c.y + anchor.y) / 2), anchor], seed: 701 + UInt64(i), closed: false),
                         .ironwork, width: 0.5, opacity: 0.6)
                sky.line(.hand([pt(c.x, c.y + 4.8), pt(c.x - 2.4, c.y + 8.6), pt(c.x + 1.2, c.y + 11.8), pt(c.x - 1.6, c.y + 15)], seed: 705 + UInt64(i), closed: false),
                         .bunting(i * 2), width: 0.8)
                sky.fill(.hand([pt(c.x, c.y - 5), pt(c.x + 3.6, c.y), pt(c.x, c.y + 4.8), pt(c.x - 3.6, c.y)], seed: 710 + UInt64(i), sharp: [0, 1, 2, 3]),
                         i == 0 ? .stripe : .roofOchre)
            }
        }
    }

    // MARK: Cache
    //
    // The morning scene is Animatable, so its body runs every frame while `reveal` animates;
    // building the world's paths is the expensive part, and it only depends on these inputs.
    private static var cache: [String: WorldArt] = [:]
    private static let cacheLock = NSLock()

    static func cached(world: WorldSnapshot, palette: ScenePalette, excluding hidden: Set<String> = [], base: Bool = true) -> WorldArt {
        let key = [world.unlockedPieceIDs.joined(separator: ","), hidden.sorted().joined(separator: ","), "\(base)",
                   "\(palette.isNight)", "\(palette.windowLit)", palette.sky.description].joined(separator: "|")
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let hit = cache[key] { return hit }
        let art = WorldArt(world: world, palette: palette, excluding: hidden, base: base)
        if cache.count > 24 { cache.removeAll() }
        cache[key] = art
        return art
    }

    /// Up to four ships that waited out a dark night, anchored beyond the bay rocks.
    static func waiting(count: Int, night: Bool) -> (Painting, [GlowSpot]) {
        var p = Painting()
        var g: [GlowSpot] = []
        p.fill(Geo.bayRocks, .rock)
        for i in 0..<min(count, 4) {
            let spot = Geo.waitingSpot(i)
            p.append(Ships.painting(.sloop, at: spot, scale: 0.62, night: night, furled: true))
            if night, let l = Ships.lightPoint(.sloop, at: spot, scale: 0.62) { g.append(GlowSpot(point: l, radius: 2, ink: .window)) }
        }
        return (p, g)
    }
}
