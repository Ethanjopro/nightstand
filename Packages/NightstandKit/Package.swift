// swift-tools-version: 6.0
import PackageDescription

// NightstandCore   – game rules, models, shared App Group store, story tables. No UI.
//                    Linked by the app, the widget extension and the (memory-starved)
//                    DeviceActivityMonitor extension.
// NightstandScenes – every piece of art, drawn in SwiftUI. Linked by the app and widgets only.
// SceneRenderer    – macOS dev tool: `swift run SceneRenderer` writes PNGs of every scene
//                    so the art can be reviewed without a simulator.
let package = Package(
    name: "NightstandKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "NightstandCore", targets: ["NightstandCore"]),
        .library(name: "NightstandScenes", targets: ["NightstandScenes"]),
    ],
    targets: [
        .target(name: "NightstandCore"),
        .target(name: "NightstandScenes", dependencies: ["NightstandCore"]),
        .executableTarget(name: "SceneRenderer", dependencies: ["NightstandCore", "NightstandScenes"]),
        .testTarget(name: "NightstandCoreTests", dependencies: ["NightstandCore"]),
        .testTarget(name: "NightstandScenesTests", dependencies: ["NightstandScenes", "NightstandCore"]),
    ],
    swiftLanguageModes: [.v5]
)
