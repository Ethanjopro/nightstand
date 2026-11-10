import CoreGraphics
import Foundation
import SwiftUI
import Testing
import NightstandCore
@testable import NightstandScenes

/// The night must stay legible in StandBy's red night mode (DECISIONS A-04). These checks used to be
/// a printout in SceneRenderer; now a palette change that breaks them fails the build.
@Suite("Night contrast")
struct ContrastTests {
    @Test func auditCoversEveryPair() {
        #expect(NightContrastAudit.checks().count == 16)
    }

    @Test(arguments: NightContrastAudit.checks())
    func passesInRedNightMode(_ check: NightContrastAudit.Check) {
        #expect(check.passes, "\(check.name): \(check.redRatio) in red mode, needs \(check.target)")
    }

    @Test func clockAndCaptionAreReadable() {
        let text = NightContrastAudit.checks().filter { $0.name.hasPrefix("clock") || $0.name.hasPrefix("caption") }
        #expect(text.count == 2)
        #expect(text.allSatisfy { $0.redRatio >= 4.5 })
    }
}

/// The Live Activity's view archive has to stay light (A-07). Budget ≈ 1.35× the busiest night
/// measured at Stage 1 (88 path views, 1,778 elements, 17 glows).
@Suite("Night complexity budget")
struct ComplexityTests {
    @Test func busiestNightStaysWithinBudget() {
        let c = NightComplexityAudit.counts(world: .lighthouse(ships: 24, waiting: 4))
        #expect(c.pathViews <= 120, "path views \(c.pathViews)")
        #expect(c.pathElements <= 2_400, "path elements \(c.pathElements)")
        #expect(c.glows <= 23, "glows \(c.glows)")
    }

    @Test func growthOnlyAddsWeight() {
        let empty = NightComplexityAudit.counts(world: .lighthouse(ships: 0))
        let town = NightComplexityAudit.counts(world: .lighthouse(ships: 24))
        #expect(town.pathViews > empty.pathViews)
    }
}

/// Every scene renders something real at every stage, lamp level, outcome and sky.
@Suite("Scene render smoke")
@MainActor
struct RenderSmokeTests {
    static let bedtime = Date(timeIntervalSince1970: 1_792_643_400)  // a fixed evening, so renders are stable
    static let wake = bedtime.addingTimeInterval(8 * 3600)
    static let lockScreen = CGSize(width: 374, height: 160)

    func night(ships: Int, lamp: LampLevel = .steady, waiting: Int = 0) -> NightSceneConfiguration {
        let at = Self.bedtime.addingTimeInterval(3 * 3600)
        return NightSceneConfiguration(world: .lighthouse(ships: ships, waiting: waiting), lamp: lamp,
                                       voyage: Self.bedtime...Self.wake, wake: Self.wake, at: at, clock: .fixed(at),
                                       caption: .litSince(Self.bedtime), rendering: .snapshot)
    }

    @Test(arguments: [0, 3, 9, 15, 24])
    func nightAtEveryStage(ships: Int) throws {
        try expectPainted(NightSceneView(night(ships: ships)), size: Self.lockScreen)
        try expectPainted(NightSceneView(night(ships: ships)).standByNightMode(), size: Self.lockScreen)
    }

    @Test(arguments: LampLevel.allCases)
    func nightAtEveryLampLevel(lamp: LampLevel) throws {
        try expectPainted(NightSceneView(night(ships: 9, lamp: lamp, waiting: 2)), size: Self.lockScreen)
    }

    @Test(arguments: NightOutcome.allCases)
    func morningForEveryOutcome(outcome: NightOutcome) throws {
        for reveal in [0.0, 1.0] {
            let config = MorningSceneConfiguration(world: .lighthouse(ships: 6, waiting: outcome == .waitedOffshore ? 1 : 0),
                                                   outcome: outcome, newPieceIDs: ["harbor.lamps"], reveal: reveal,
                                                   rendering: .snapshot)
            try expectPainted(MorningSceneView(config), size: CGSize(width: 393, height: 852))
        }
    }

    @Test(arguments: SkyTime.allCases)
    func dioramaForEverySky(sky: SkyTime) throws {
        try expectPainted(WorldDioramaView(DioramaConfiguration(world: .lighthouse(ships: 15), sky: sky, rendering: .snapshot)),
                          size: CGSize(width: 158, height: 158))
    }

    /// Renders `view` and checks it is the right size and isn't blank.
    func expectPainted<V: View>(_ view: V, size: CGSize, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 1
        let image = try #require(renderer.cgImage, sourceLocation: sourceLocation)
        #expect(image.width == Int(size.width) && image.height == Int(size.height), sourceLocation: sourceLocation)
        #expect(distinctColours(in: image) >= 8, "looks blank", sourceLocation: sourceLocation)
    }

    /// Distinct colours on a coarse grid (cheap, and enough to tell a painting from a flat fill).
    func distinctColours(in image: CGImage) -> Int {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var seen = Set<UInt32>()
        for y in stride(from: 0, to: h, by: max(1, h / 24)) {
            for x in stride(from: 0, to: w, by: max(1, w / 24)) {
                let i = (y * w + x) * 4
                seen.insert(UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2]))
            }
        }
        return seen.count
    }
}

/// The app's full-screen night keeps its clock and caption clear of the island or notch; the
/// system surfaces pass no insets and keep the layout they were drawn for.
@Suite("Night type and the safe area")
struct NightTypeInsetTests {
    let landscape = SceneCamera.night(CGSize(width: 874, height: 402))
    let portrait = SceneCamera.night(CGSize(width: 402, height: 874))

    @Test func surfacesWithoutInsetsKeepTheirMargin() {
        let band = SceneCamera.night(CGSize(width: 374, height: 160))
        let type = NightTypeLayout.make(band)
        #expect(type.origin.x == band.margin)
        #expect(type.bounds.minX == band.margin)
    }

    @Test func landscapeTypeStartsPastTheIsland() {
        let type = NightTypeLayout.make(landscape, insets: EdgeInsets(top: 0, leading: 62, bottom: 21, trailing: 62))
        #expect(type.origin.x == 62)
        #expect(type.bounds.minX == 62)
        // A margin wider than the inset still wins.
        let narrow = NightTypeLayout.make(landscape, insets: EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
        #expect(narrow.origin.x == landscape.margin)
    }

    @Test func portraitTypeStaysBelowTheIsland() {
        let plain = NightTypeLayout.make(portrait)
        let inset = NightTypeLayout.make(portrait, insets: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0))
        #expect(inset.origin == plain.origin)
        let deep = NightTypeLayout.make(portrait, insets: EdgeInsets(top: 140, leading: 0, bottom: 0, trailing: 0))
        #expect(deep.bounds.minY >= 140)
    }
}
