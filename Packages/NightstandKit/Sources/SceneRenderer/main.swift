import AppKit
import SwiftUI
import NightstandCore
import NightstandScenes

// Renders every scene to PNG so the art can be reviewed without a simulator:
//   swift run SceneRenderer [output-dir] [group ...]
// Groups: audit night lamps waiting morning diorama glyph icon (default: all), plus "probe"
// (live caption formats and the .still/.animated paths, for spot checks) and "store" (the StandBy
// frames for App Store screenshots, used by scripts/app-store-screenshots.sh).
// Night scenes are rendered twice: full colour, and through .standByNightMode() ("-red").

@MainActor
func render<V: View>(_ view: V, size: CGSize, scale: CGFloat = 2, scheme: ColorScheme = .dark, opaque: Bool = false, to url: URL) {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).environment(\.colorScheme, scheme))
    renderer.scale = scale
    renderer.isOpaque = opaque
    guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
        print("✗ \(url.lastPathComponent)"); return
    }
    try? png.write(to: url)
    print("✓ \(url.lastPathComponent)")
}

@MainActor
func main() {
    var args = Array(CommandLine.arguments.dropFirst())
    let outPath = args.first.map { $0.hasPrefix("/") || $0.hasPrefix(".") ? $0 : "../../renders" } ?? "../../renders"
    if let first = args.first, first == outPath { args.removeFirst() }
    let groups = Set(args.isEmpty ? ["audit", "night", "lamps", "waiting", "morning", "diorama", "glyph", "icon"] : args)
    let out = URL(fileURLWithPath: outPath, isDirectory: true)
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    func file(_ name: String) -> URL { out.appendingPathComponent(name + ".png") }

    // A fixed evening so renders are identical run to run: 22:30 → 06:30.
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "America/Chicago")!
    let start = cal.date(from: DateComponents(year: 2026, month: 10, day: 21, hour: 22, minute: 30))!
    let wake = start.addingTimeInterval(8 * 3600)
    let window = NightWindow(start: start, end: wake)
    let lockScreen = CGSize(width: 374, height: 160)
    let standBy = CGSize(width: 852, height: 393)

    func night(_ world: WorldSnapshot, lamp: LampLevel = .steady, hours: Double = 3.2) -> NightSceneConfiguration {
        let at = start.addingTimeInterval(hours * 3600)
        return NightSceneConfiguration(world: world, lamp: lamp, voyage: start...Voyage.arrival(window: window, lamp: lamp), wake: wake,
                                       at: at, clock: .fixed(at), caption: .litSince(start), rendering: .snapshot)
    }
    func both(_ config: NightSceneConfiguration, _ size: CGSize, _ name: String) {
        render(NightSceneView(config), size: size, to: file(name))
        render(NightSceneView(config).standByNightMode(), size: size, to: file(name + "-red"))
    }

    if groups.contains("store") {
        // StandBy doesn't run in the Simulator, so its App Store frames (6.9″ landscape, 2868×1320 px,
        // no alpha) come from the very view the Live Activity draws.
        let store = CGSize(width: 1434, height: 660)
        let config = night(WorldSnapshot.lighthouse(ships: 14))
        render(NightSceneView(config), size: store, opaque: true, to: file("store-standby"))
        render(NightSceneView(config).standByNightMode(), size: store, opaque: true, to: file("store-standby-red"))
    }

    if groups.contains("night") {
        for ships in [0, 3, 9, 15, 24] {
            let world = WorldSnapshot.lighthouse(ships: ships)
            both(night(world), lockScreen, "night-lock-\(ships)")
            both(night(world), standBy, "night-standby-\(ships)")
        }
        // The voyage across the night, and arrival at wake-up.
        for (i, h) in [0.4, 4.0, 7.2, 8.0].enumerated() {
            both(night(.lighthouse(ships: 9), hours: h), lockScreen, "voyage-\(i)")
        }
        both(night(.lighthouse(ships: 9)), CGSize(width: 393, height: 852), "night-portrait-9")
    }
    if groups.contains("lamps") {
        for lamp in LampLevel.allCases {
            both(night(.lighthouse(ships: 9), lamp: lamp, hours: 5), lockScreen, "lamp-\(lamp)")
            both(night(.lighthouse(ships: 9), lamp: lamp, hours: 5), standBy, "lamp-standby-\(lamp)")
        }
    }
    if groups.contains("waiting") {
        for waiting in [1, 3] {
            both(night(.lighthouse(ships: 6, waiting: waiting)), lockScreen, "waiting-\(waiting)")
        }
        both(night(.lighthouse(ships: 15, waiting: 2), lamp: .dim), standBy, "waiting-standby-2")
    }
    if groups.contains("morning") {
        let outcomes: [NightOutcome] = NightOutcome.allCases
        for outcome in outcomes {
            let world = WorldSnapshot.lighthouse(ships: 12, waiting: outcome == .waitedOffshore ? 1 : 0)
            // The twelfth ship built the garden this morning (it gets the entrance).
            let newPieces = outcome.shipDocked ? [LighthouseWorld.catalog[11].id] : []
            for reveal in [0, 0.35, 0.65, 0.9, 1.0] {
                let config = MorningSceneConfiguration(world: world, outcome: outcome, newPieceIDs: newPieces, reveal: reveal, rendering: .snapshot)
                let tag = "\(outcome.rawValue)-\(Int(reveal * 100))"
                render(MorningSceneView(config), size: CGSize(width: 393, height: 852), to: file("morning-portrait-\(tag)"))
                render(MorningSceneView(config), size: CGSize(width: 852, height: 393), to: file("morning-landscape-\(tag)"))
            }
        }
        for ships in [0, 3, 24] {
            render(MorningSceneView(MorningSceneConfiguration(world: .lighthouse(ships: ships), outcome: .clearNight, rendering: .snapshot)),
                   size: CGSize(width: 393, height: 852), to: file("morning-stage-\(ships)"))
        }
    }
    if groups.contains("diorama") {
        let sizes: [(String, CGSize)] = [("small", CGSize(width: 158, height: 158)), ("medium", CGSize(width: 338, height: 158)),
                                         ("large", CGSize(width: 338, height: 354)), ("header", CGSize(width: 393, height: 260))]
        for sky in SkyTime.allCases {
            for (name, size) in sizes {
                for ships in [3, 15] {
                    let lamp: LampLevel? = sky == .day ? nil : .steady
                    render(WorldDioramaView(DioramaConfiguration(world: .lighthouse(ships: ships), sky: sky, lamp: lamp, rendering: .snapshot)),
                           size: size, to: file("diorama-\(sky.rawValue)-\(name)-\(ships)"))
                }
            }
        }
        for ships in [0, 9, 24] {
            render(WorldDioramaView(DioramaConfiguration(world: .lighthouse(ships: ships), sky: .dusk, lamp: .steady, rendering: .snapshot)),
                   size: CGSize(width: 338, height: 354), to: file("diorama-stage-\(ships)"))
        }
        // Dusk before the lamp is lit: the unlit lantern is the invitation.
        render(WorldDioramaView(DioramaConfiguration(world: .lighthouse(ships: 4), sky: .dusk, lamp: nil, rendering: .snapshot)),
               size: CGSize(width: 158, height: 158), to: file("diorama-dusk-unlit-small-4"))
        render(WorldDioramaView(DioramaConfiguration(world: .lighthouse(ships: 9), sky: .night, lamp: .steady, rendering: .snapshot)).standByNightMode(),
               size: CGSize(width: 158, height: 158), to: file("diorama-night-small-9-red"))
    }
    if groups.contains("glyph") {
        for (scheme, name) in [(ColorScheme.dark, "dark"), (.light, "light")] {
            let bg: Color = scheme == .dark ? .black : .white
            let fg: Color = scheme == .dark ? .white : .black
            for lamp in [LampLevel.steady, .dim, .dark] {
                for pts in [28.0, 60.0] {
                    render(LighthouseGlyph(lamp: lamp).foregroundStyle(fg).frame(width: pts, height: pts).background(bg),
                           size: CGSize(width: pts, height: pts), scale: 4, scheme: scheme, to: file("glyph-\(name)-\(lamp)-\(Int(pts))"))
                }
            }
            // As the system shows it: inside a 28 pt circle (Dynamic Island / StandBy minimal).
            render(ZStack { Circle().fill(scheme == .dark ? Color(white: 0.12) : Color(white: 0.9)); LighthouseGlyph(lamp: .steady).foregroundStyle(fg).padding(5) }
                    .frame(width: 28, height: 28).background(bg),
                   size: CGSize(width: 28, height: 28), scale: 6, scheme: scheme, to: file("glyph-circle-\(name)"))
        }
        render(LighthouseGlyph(lamp: .steady).foregroundStyle(.white).frame(width: 28, height: 28).background(Color.black).standByNightMode(),
               size: CGSize(width: 28, height: 28), scale: 6, to: file("glyph-red"))
    }
    if groups.contains("audit") {
        print(NightContrastAudit.report())
        print(NightComplexityAudit.report(world: .lighthouse(ships: 24, waiting: 4)))
    }
    if groups.contains("probe") {
        // What the live (system-updated) caption formats look like.
        let lit = Date().addingTimeInterval(-11_525)  // 3h 12m 5s ago
        let day = lit..<lit.addingTimeInterval(86400)
        let offset: SystemFormatStyle.DateOffset = .offset(to: lit, allowedFields: [.hour, .minute], maxFieldCount: 2, sign: .never)
        let timer: SystemFormatStyle.Timer = .timer(countingUpIn: day, showsHours: true, maxFieldCount: 2, maxPrecision: .seconds(60))
        let now = TimeDataSource<Date>.currentDate
        let a: Text = Text(now, format: offset)
        let b: Text = Text(now, format: timer)
        let c: Text = Text(timerInterval: lit...lit.addingTimeInterval(86400), countsDown: false)
        let d: Text = Text(lit, style: .relative)
        let probe = VStack(alignment: .leading) { a; b; c; d; SceneCaptionText(.litSince(lit)) }
        render(probe.font(.system(size: 16, weight: .medium, design: .rounded)).foregroundStyle(.white).padding().background(Color.black),
               size: CGSize(width: 360, height: 180), to: file("probe-caption"))
        render(NightSceneView(NightSceneConfiguration(world: .lighthouse(ships: 9), lamp: .steady, voyage: start...wake, wake: wake,
                                                      clock: .live, caption: .litSince(start), rendering: .still)),
               size: lockScreen, to: file("probe-still"))
        render(NightSceneView(NightSceneConfiguration(world: .lighthouse(ships: 9), lamp: .steady, voyage: start...wake, wake: wake,
                                                      at: start.addingTimeInterval(3 * 3600), clock: .fixed(start.addingTimeInterval(3 * 3600)),
                                                      caption: .litSince(start), rendering: .animated)),
               size: lockScreen, to: file("probe-animated"))
    }
    if groups.contains("icon") {
        render(AppIconArt(), size: CGSize(width: 1024, height: 1024), scale: 1, opaque: true, to: file("icon-1024"))
        render(AppIconArt().clipShape(RoundedRectangle(cornerRadius: 230, style: .continuous)).frame(width: 1024, height: 1024).background(Color.white),
               size: CGSize(width: 1024, height: 1024), scale: 0.125, scheme: .light, to: file("icon-128-preview"))
    }
}

MainActor.assumeIsolated { main() }
