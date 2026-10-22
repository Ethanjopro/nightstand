import AppKit
import SwiftUI
import NightstandCore
import NightstandScenes

// Renders every scene to PNG so the art can be reviewed without a simulator:
//   swift run SceneRenderer [output-dir]     (default: ../../renders)

@MainActor
func render<V: View>(_ view: V, size: CGSize, scale: CGFloat = 2, to url: URL) {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).environment(\.colorScheme, .dark))
    renderer.scale = scale
    guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
        print("✗ \(url.lastPathComponent)"); return
    }
    try? png.write(to: url)
    print("✓ \(url.lastPathComponent)")
}

@MainActor
func main() {
    let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "../../renders", isDirectory: true)
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

    let start = Calendar.current.date(bySettingHour: 22, minute: 30, second: 0, of: Date())!
    let wake = start.addingTimeInterval(8 * 3600)
    let lockScreen = CGSize(width: 374, height: 160)
    let standBy = CGSize(width: 852, height: 393)

    for ships in [0, 3, 9, 15, 24] {
        let world = WorldSnapshot.lighthouse(ships: ships)
        for (name, size) in [("lock", lockScreen), ("standby", standBy)] {
            let config = NightSceneConfiguration(world: world, lamp: .steady, voyage: start...wake, wake: wake,
                                                 at: start.addingTimeInterval(3 * 3600), clock: .fixed(start.addingTimeInterval(3 * 3600)),
                                                 caption: .litSince(start), rendering: .snapshot)
            render(NightSceneView(config), size: size, to: out.appendingPathComponent("night-\(name)-\(ships).png"))
            render(NightSceneView(config).standByNightMode(), size: size, to: out.appendingPathComponent("night-\(name)-\(ships)-red.png"))
        }
        render(MorningSceneView(MorningSceneConfiguration(world: world, outcome: .clearNight, rendering: .snapshot)),
               size: CGSize(width: 393, height: 852), to: out.appendingPathComponent("morning-\(ships).png"))
        for sky in SkyTime.allCases {
            render(WorldDioramaView(DioramaConfiguration(world: world, sky: sky, rendering: .snapshot)),
                   size: CGSize(width: 170, height: 170), to: out.appendingPathComponent("diorama-\(sky.rawValue)-\(ships).png"))
        }
    }
    for lamp in LampLevel.allCases {
        let config = NightSceneConfiguration(world: .lighthouse(ships: 9), lamp: lamp, voyage: start...wake, wake: wake,
                                             at: start.addingTimeInterval(5 * 3600), clock: .fixed(start.addingTimeInterval(5 * 3600)),
                                             caption: .text("Lamp lit 5h 0m"), rendering: .snapshot)
        render(NightSceneView(config), size: lockScreen, to: out.appendingPathComponent("lamp-\(lamp).png"))
    }
}

MainActor.assumeIsolated { main() }
