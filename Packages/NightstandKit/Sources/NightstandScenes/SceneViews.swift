import SwiftUI
import NightstandCore

// CONTRACT (stable API used by the app and widgets). The art pass replaces the bodies;
// keep the type names and initializers.

/// The night: lighthouse on its cliff, lamp and beam, stars, the ship's voyage, the clock in the sky.
/// Must read clearly as red-on-black (StandBy night mode) and at Lock Screen size (~374×160 pt).
public struct NightSceneView: View {
    public var configuration: NightSceneConfiguration
    public init(_ configuration: NightSceneConfiguration) { self.configuration = configuration }

    public var body: some View {
        GeometryReader { geo in
            NightCanvas(configuration: configuration, size: geo.size)
        }
        .background(Color.black)
        // With no height proposed (a Live Activity sizing itself), take the Lock Screen
        // band: 160 pt is the HIG maximum and what this layout is drawn for.
        .frame(idealWidth: 374, idealHeight: 160)
    }
}

/// The morning: the same lighthouse at sunrise, ship docked, keeper stretching.
public struct MorningSceneView: View {
    public var configuration: MorningSceneConfiguration
    public init(_ configuration: MorningSceneConfiguration) { self.configuration = configuration }

    public var body: some View {
        GeometryReader { geo in
            MorningCanvas(configuration: configuration, size: geo.size)
        }
        .frame(idealWidth: 393, idealHeight: 852)
    }
}

extension MorningSceneView {
    /// A closer framing for while the scene plays alone, before the "While you slept" card:
    /// the zoom and anchor for a `scaleEffect` on a view of `size`, so the ship tying up, the
    /// keeper's stretch and anything new read on a portrait screen. `(1, .center)` when nothing
    /// gains from it (landscape, or a subject that already fills the width).
    public static func closeUp(_ configuration: MorningSceneConfiguration, in size: CGSize) -> (scale: CGFloat, anchor: UnitPoint) {
        MorningCloseUp.framing(configuration, in: size)
    }
}

/// `reveal` interpolates frame by frame inside `withAnimation`, so one animation plays the
/// whole staged sunrise (sky, sun, ship, keeper, new pieces) in order.
extension MorningSceneView: Animatable {
    public var animatableData: Double {
        get { configuration.reveal }
        set { configuration.reveal = newValue }
    }
}

/// The world at a time of day, for widgets, the home screen and the world view.
public struct WorldDioramaView: View {
    public var configuration: DioramaConfiguration
    public init(_ configuration: DioramaConfiguration) { self.configuration = configuration }

    public var body: some View {
        GeometryReader { geo in
            DioramaCanvas(configuration: configuration, size: geo.size)
        }
        .frame(idealWidth: 338, idealHeight: 354)
    }

    /// Where the painted lantern sits in a diorama of `size`, in the view's own coordinates.
    /// The home screen starts the ignition beam here, so the light leaves the lighthouse.
    public static func lampPoint(in size: CGSize) -> CGPoint {
        SceneCamera.diorama(size).point(Geo.lamp)
    }
}

/// A tiny lighthouse mark for accessory widgets, the Dynamic Island and StandBy's minimal view.
/// Monochrome and template-friendly: it paints with the inherited foreground style
/// (.primary / .secondary), so set `.foregroundStyle(...)` to colour it.
public struct LighthouseGlyph: View {
    public var lamp: LampLevel
    public init(lamp: LampLevel = .steady) { self.lamp = lamp }

    public var body: some View {
        LighthouseGlyphBody(lamp: lamp)
    }
}
