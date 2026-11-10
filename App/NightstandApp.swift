import SwiftUI
import SwiftData
import NightstandCore

@main
struct NightstandApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: AppModel
    /// The keeper's log (SwiftData). App-only; game rules never depend on it (D-05).
    private let logContainer: ModelContainer
    /// Finishes tip transactions that complete outside the tip sheet (D-27).
    private let tipTransactions = TipJar.finishTransactionsAsTheyArrive()

    init() {
        // The log must be listening before anything can resolve a night, so the very first morning is
        // written down: `model.refresh()` (from `.task`, scene activation, or a LiveActivityIntent that
        // launches the app in the background) is what calls `NightLogRecorder.record`.
        var container = NightLogStore.makeContainer()
        var store = SharedStore.shared
        #if DEBUG
        if let showcase = Showcase.store {
            container = NightLogStore.makeContainer(storeURL: Showcase.logURL)
            store = showcase
        }
        #endif
        NightLogRecorder.sink = { [container] result in
            NightLogStore.record(result, in: container.mainContext)
        }
        // A device that already has nights in the shared state starts with a filled book.
        NightLogStore.backfillIfEmpty(from: store.load().recentNights, in: container.mainContext)
        logContainer = container

        // Created (and registered as the intent's LampService) at process launch, so a
        // LiveActivityIntent that launches the app in the background finds it ready.
        _model = State(initialValue: AppModel.shared)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .dynamicTypeSize(...DS.largestText)
                .task { await model.refresh() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await model.refresh() } }
                }
        }
        .modelContainer(logContainer)
    }
}

extension AppModel {
    /// Widget and Live Activity taps land here.
    func handle(_ url: URL) async {
        guard url.scheme == DeepLink.scheme else { return }
        await refresh()
        if url.host == "light", state.hasOnboarded, case .ready = availability {
            _ = try? await lightLamp()
        }
        #if DEBUG
        // nightstand://debug/end-live-activity — the debug menu's "End the Live Activity", reachable
        // from a Shortcut or `xcrun simctl openurl`, to try the StandBy restart without the UI.
        if url.host == "debug", url.path == "/end-live-activity" {
            await debugEndLiveActivity()
        }
        // nightstand://debug/lamp/flicker (or dim, dark) — the debug menu's phone-use buttons, for
        // demo recordings and device checks without opening a sheet.
        if url.host == "debug", url.pathComponents.count == 3, url.pathComponents[1] == "lamp",
           let level = LampLevel.allCases.first(where: { "\($0)" == url.lastPathComponent }) {
            await simulate(level)
        }
        #endif
    }
}
