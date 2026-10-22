import SwiftUI
import NightstandCore

@main
struct NightstandApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: AppModel

    init() {
        // Created (and registered as the intent's LampService) at process launch, so a
        // LiveActivityIntent that launches the app in the background finds it ready.
        _model = State(initialValue: AppModel.shared)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task { await model.refresh() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await model.refresh() } }
                }
                .onOpenURL { url in Task { await model.handle(url) } }
        }
    }
}

extension AppModel {
    /// Widget and Live Activity taps land here.
    func handle(_ url: URL) async {
        guard url.scheme == DeepLink.scheme else { return }
        await refresh()
        if url.host == "light", case .ready = availability {
            _ = try? await lightLamp()
        }
    }
}
