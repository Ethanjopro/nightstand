import SwiftUI
import NightstandCore

/// Sheets reachable from anywhere.
enum AppSheet: String, Identifiable {
    case settings, world, log, debug, gallery
    var id: String { rawValue }
}

/// Lightweight navigation state shared through the environment.
@MainActor
@Observable
final class Router {
    var sheet: AppSheet?
}

/// Picks the screen for the game's phase. Each screen lives in its own feature folder.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var router = Router()

    var body: some View {
        Group {
            switch model.phase {
            case .onboarding: OnboardingView()
            case .day: HomeView()
            case .night(let night): NightView(night: night)
            case .morning(let result): MorningView(result: result)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: model.phase)
        .environment(router)
        // Every nightstand:// link lands here. Night and morning are already shown by phase;
        // "light" lights the lamp (AppModel.handle); "world" opens the world.
        .onOpenURL { url in
            if url.host == "world", model.state.hasOnboarded { router.sheet = .world }
            Task { await model.handle(url) }
        }
        #if DEBUG
        .task {
            // Showcase launches (`-screen settings`) open a sheet without a tap.
            if let screen = Showcase.screen, model.state.hasOnboarded {
                router.sheet = AppSheet(rawValue: screen == "tips" ? "settings" : screen)
            }
        }
        #endif
        .sheet(item: Binding(get: { router.sheet }, set: { router.sheet = $0 })) { sheet in
            Group {
                switch sheet {
                case .settings: SettingsView()
                case .world: WorldView()
                case .log: KeepersLogView()
                case .debug: DebugMenuView()
                case .gallery: SurfaceGalleryView()
                }
            }
            .environment(model)
            .environment(router)
            .dynamicTypeSize(...DS.largestText)
        }
    }
}
