import SwiftUI
import NightstandCore

/// The app icon: the lighthouse at dusk with its lamp just lit, the beam reaching across the
/// sea. Nothing else — no town, no ships, no type — so it reads at 29 pt (brief §1: take
/// things out). Rendered full-bleed and opaque by SceneRenderer; the system rounds the corners.
public struct AppIconArt: View {
    public init() {}

    public var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let size = CGSize(width: side, height: side)
            // The tower fills a little under half the height, slightly right of centre.
            let cam = SceneCamera(size: size, scale: side * 0.0043, origin: CGPoint(x: side * 0.6, y: side * 0.75))
            let palette = Self.palette
            ZStack(alignment: .topLeading) {
                SkyLayer(palette: palette, camera: cam)
                StarsLayer(color: palette.stars!, camera: cam, avoid: [CGRect(x: 0, y: side * 0.42, width: side, height: side)], opacity: 0.75, maxCount: 13)
                SeaLayer(palette: palette, camera: cam)
                LampLight(lamp: .steady, palette: palette, camera: cam, flare: 0.25)
                PaintingView(Self.land, palette: palette, camera: cam)
                PaintingView(Lighthouse.painting(lamp: .steady, palette: palette), palette: palette, camera: cam)
            }
            .frame(width: side, height: side)
            .clipped()
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    /// Dusk deepening into night: the hour the lamp is lit.
    static let palette: ScenePalette = {
        var p = ScenePalette.dusk
        p.sky = [Color(hex: 0x1F1A36), Color(hex: 0x3A2C52), Color(hex: 0x8A5672), Color(hex: 0xE8907A)]
        p.sea = [Color(hex: 0xB86E76), Color(hex: 0x6E4A6C), Color(hex: 0x3E2E4E)]
        p.cliff = Color(hex: 0x2C2034)
        p.cliffLedge = Color(hex: 0x241A2C)
        p.rock = Color(hex: 0x221A2A)
        return p
    }()

    private static let plateau = Geo.plateau

    static let land: Painting = {
        var p = Painting()
        // A simpler headland than the world's: the tower on its tip, the land falling away to the
        // sea on the left in two rocky steps. No quay, no harbor.
        p.fill(.hand([pt(-190, 140), pt(-150, 64), pt(-104, 40), pt(-70, 22), pt(-54, 4), pt(-38, -10), pt(-30, -26),
                      pt(-18, plateau), pt(40, plateau - 0.6), pt(140, plateau - 2), pt(320, plateau - 2), pt(320, 260), pt(-190, 260)],
                     wobble: 0.6, seed: 1501, sharp: [9, 10, 11], round: 0.7), .cliff)
        p.fill(.hand([pt(-60, 14), pt(-46, 12.6), pt(-38, 15), pt(-50, 16.4)], wobble: 0.2, seed: 1502), .cliffLedge)
        p.fill(.hand([pt(-34, -16), pt(-24, -17.4), pt(-18, -15), pt(-28, -14)], wobble: 0.2, seed: 1503), .cliffLedge)
        p.fill(.hand([pt(-112, 52), pt(-96, 49), pt(-84, 53), pt(-100, 55)], wobble: 0.2, seed: 1504), .cliffLedge)
        return p
    }()
}
