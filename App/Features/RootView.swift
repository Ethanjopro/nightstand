import SwiftUI
import NightstandCore
import NightstandScenes

/// Placeholder root (replaced by the app-experience pass).
struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 16) {
            Text("Nightstand").font(.largeTitle)
            Text("\(model.state.progress.shipsDocked) ships · streak \(model.displayedStreak)")
            switch model.phase {
            case .onboarding:
                Button("Begin") { model.completeOnboarding(schedule: SleepSchedule()) }
            case .day:
                Button("Fast-forward night") { Task { try? await model.lightLamp(fastForward: true) } }
            case .night:
                Button("Jump to morning") { Task { await model.jumpToMorning() } }
            case .morning(let result):
                Text(MorningStoryWriter.story(for: result).lines.joined(separator: "\n"))
                Button("Done") { model.markMorningSeen() }
            }
        }
        .padding()
    }
}
