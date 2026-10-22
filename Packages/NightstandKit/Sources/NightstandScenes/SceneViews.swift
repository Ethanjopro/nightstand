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
        ZStack {
            Color.black
            VStack(spacing: 4) {
                SceneClockText(configuration.clock)
                    .font(.system(size: 48, weight: .light, design: .rounded))
                if let caption = configuration.caption { SceneCaptionText(caption).font(.caption) }
            }
            .foregroundStyle(.white)
        }
    }
}

/// The morning: the same lighthouse at sunrise, ship docked, keeper stretching.
public struct MorningSceneView: View {
    public var configuration: MorningSceneConfiguration
    public init(_ configuration: MorningSceneConfiguration) { self.configuration = configuration }

    public var body: some View {
        LinearGradient(colors: [Color(red: 0.98, green: 0.78, blue: 0.65), Color(red: 0.96, green: 0.84, blue: 0.56)],
                       startPoint: .top, endPoint: .bottom)
    }
}

/// The world at a time of day, for widgets, the home screen and the world view.
public struct WorldDioramaView: View {
    public var configuration: DioramaConfiguration
    public init(_ configuration: DioramaConfiguration) { self.configuration = configuration }

    public var body: some View {
        Color.indigo.overlay(Text("\(configuration.world.unlockedPieceIDs.count) pieces").foregroundStyle(.white))
    }
}

/// A tiny lighthouse mark for accessory widgets, the Dynamic Island and the app icon.
public struct LighthouseGlyph: View {
    public var lamp: LampLevel
    public init(lamp: LampLevel = .steady) { self.lamp = lamp }

    public var body: some View {
        Image(systemName: "light.beacon.max.fill")
    }
}
