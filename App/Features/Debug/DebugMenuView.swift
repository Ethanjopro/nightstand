import SwiftUI
import NightstandCore
import NightstandScenes

/// The debug menu: fast-forward a night, make the lamp flicker, dim or go dark, jump to morning,
/// reset everything, open the surface gallery. Every action maps one to one onto `AppModel`, and the
/// read-outs show the numbers the rules are working from. SF Mono, because this is a workbench.
struct DebugMenuView: View {

    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var logContext

    @State private var confirmsReset = false
    @State private var status: String?

    private var activeNight: ActiveNight? { model.state.activeNight }

    var body: some View {
        NavigationStack {
            List {
                nightSection
                phoneUseSection
                readoutsSection
                toolsSection
                resetSection
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(DS.Shell.paper.ignoresSafeArea())
            .navigationTitle("Debug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(DS.Shell.paper, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(DS.Shell.ui(.body, weight: .semibold))
                }
            }
            .confirmationDialog("Reset everything?", isPresented: $confirmsReset, titleVisibility: .visible) {
                Button("Reset all state", role: .destructive) { reset() }
            } message: {
                Text("Clears your schedule, world, progress and the keeper's log, and returns to onboarding.")
            }
        }
        .preferredColorScheme(.dark)
        .tint(DS.Shell.sage)
    }

    // MARK: Actions

    private var nightSection: some View {
        Section {
            action("Fast-forward a night", detail: "1 min = 1 h. Your window plays in \(fastForwardMinutes) min.",
                   symbol: "forward.fill", enabled: activeNight == nil) {
                fastForward()
            }
            action("Rehearsal night", detail: "Your whole window in \(Int(GameConstants.rehearsalLength / 60)) min, watched by real Screen Time on an iPhone. Dock it in StandBy.",
                   symbol: "timer", enabled: activeNight == nil) {
                rehearse()
            }
            action("Jump to morning", detail: "Resolves the lit night as if wake-up had come.",
                   symbol: "sunrise.fill", enabled: activeNight != nil) {
                jumpToMorning()
            }
            action("End the Live Activity", detail: "As iOS does at 8 h. Reopen the app to see it come back.",
                   symbol: "rectangle.badge.xmark", enabled: activeNight != nil) {
                Task {
                    await model.debugEndLiveActivity()
                    status = "Ended tonight's Live Activity. Lock, then reopen the app."
                }
            }
        } header: {
            header("Night")
        } footer: {
            if let status {
                Text(status).font(DS.Shell.mono(.caption))
            }
        }
        .listRowBackground(DS.Shell.card)
    }

    private var phoneUseSection: some View {
        Section {
            action("Lamp flickers", detail: "As if the phone was used for about \(ScoringExplainer.minutes(GameConstants.flickerAfter)).",
                   symbol: "flame", enabled: activeNight != nil) { simulate(.flicker) }
            action("Lamp dims", detail: "About \(ScoringExplainer.minutes(GameConstants.dimAfter)) of use.",
                   symbol: "lightbulb", enabled: activeNight != nil) { simulate(.dim) }
            action("Lamp goes dark", detail: "About \(ScoringExplainer.minutes(GameConstants.darkAfter)) of use.",
                   symbol: "lightbulb.slash", enabled: activeNight != nil) { simulate(.dark) }
        } header: {
            header("Phone use")
        } footer: {
            if activeNight == nil {
                Text("Light the lamp first. These work while a night is lit.").font(DS.Shell.mono(.caption))
            }
        }
        .listRowBackground(DS.Shell.card)
    }

    private var toolsSection: some View {
        Section {
            action("Surface gallery", detail: "Widgets, Live Activity and StandBy at their real sizes.",
                   symbol: "square.grid.2x2", enabled: true) {
                router.swap(to: .gallery)
            }
            // Screen Time monitor extension activity, for the Stage-2 device checks.
            NavigationLink {
                MonitorLogView()
            } label: {
                Label("StandBy & Screen Time log", systemImage: "list.bullet.rectangle")
            }
        } header: {
            header("Tools")
        }
        .listRowBackground(DS.Shell.card)
    }

    private var resetSection: some View {
        Section {
            Button(role: .destructive) { confirmsReset = true } label: {
                Label("Reset all state", systemImage: "trash")
                    .font(DS.Shell.ui(.body))
            }
        }
        .listRowBackground(DS.Shell.card)
    }

    // MARK: Read-outs

    private var readoutsSection: some View {
        Section {
            // Refreshed every second: the lamp level and countdowns depend on the clock.
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(readouts(at: timeline.date), id: \.key) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(line.key).foregroundStyle(DS.Shell.secondary)
                            Spacer(minLength: 8)
                            Text(line.value)
                                .foregroundStyle(DS.Color.moonlight)
                                .multilineTextAlignment(.trailing)
                                .textSelection(.enabled)
                        }
                        .font(DS.Shell.mono(.caption))
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            header("Read-outs")
        }
        .listRowBackground(DS.Shell.card)
    }

    /// What iOS has pending for the bedtime reminder.
    private var reminderText: String {
        guard model.state.preferences.bedtimeReminder else { return "off" }
        guard model.reminderPermission == .allowed else { return "on, but not allowed" }
        guard let next = model.pendingReminders.first else { return "none pending" }
        return "\(model.pendingReminders.count) · next \(next.formatted(.dateTime.weekday(.abbreviated).hour().minute()))"
    }

    private struct Readout { let key: String; let value: String }

    private func readouts(at now: Date) -> [Readout] {
        let progress = model.state.progress
        var lines = [
            Readout(key: "phase", value: phaseText),
            Readout(key: "now", value: Self.time(now)),
            Readout(key: "schedule", value: "\(model.state.schedule.bedtime)–\(model.state.schedule.wake) (\(model.state.schedule.durationText))"),
            Readout(key: "reminders", value: reminderText),
        ]
        if let night = activeNight {
            lines += [
                Readout(key: "window", value: "\(Self.time(night.window.start))–\(Self.time(night.window.end))"),
                Readout(key: "wake in", value: Self.countdown(night.window.end.timeIntervalSince(now))),
                Readout(key: "lit at", value: Self.time(night.litAt)),
                Readout(key: "lamp", value: String(describing: model.currentLamp)),
                Readout(key: "voyage end", value: model.voyageEnd.map(Self.time) ?? "none"),
                Readout(key: "ledger total", value: Self.countdown(model.ledger?.total() ?? 0)),
                Readout(key: "fast-forward", value: night.isFastForward ? "yes" : "no"),
            ]
        } else {
            lines.append(Readout(key: "ledger total", value: "no night lit"))
        }
        lines += [
            Readout(key: "ships docked", value: "\(progress.shipsDocked) (waiting \(progress.shipsWaiting))"),
            Readout(key: "streak / best", value: "\(progress.currentStreak) / \(progress.bestStreak)"),
            Readout(key: "kept / perfect", value: "\(progress.nightsKept) / \(progress.perfectNights)"),
            Readout(key: "world stage", value: String(describing: model.world.stage)),
            Readout(key: "detector", value: "\(model.detector.kind.rawValue)\(model.detector.isAvailable ? "" : " (unavailable)") · mode \(model.state.preferences.detectorMode.rawValue)"),
            Readout(key: "notice", value: model.notice ?? "none"),
        ]
        return lines
    }

    private var phaseText: String {
        switch model.phase {
        case .onboarding: "onboarding"
        case .day: "day"
        case .night(let night): "night · \(night.shipName)"
        case .morning(let result): "morning · \(result.outcome.rawValue)"
        }
    }

    // MARK: Doing things

    private var fastForwardMinutes: Int {
        Int(model.state.schedule.nominalDuration / GameConstants.fastForwardScale / 60)
    }

    private func rehearse() {
        Task {
            do {
                let night = try await model.lightLamp(practiceLength: GameConstants.rehearsalLength)
                status = "Rehearsal lit for the \(night.shipName)."
                dismiss()
            } catch {
                status = "Couldn't light the lamp: \(error)"
            }
        }
    }

    private func fastForward() {
        Task {
            do {
                let night = try await model.lightLamp(fastForward: true)
                status = "Lit for the \(night.shipName)."
                dismiss()   // the night view is the point
            } catch {
                status = "Couldn't light the lamp: \(error)"
            }
        }
    }

    private func jumpToMorning() {
        Task {
            await model.jumpToMorning()
            dismiss()
        }
    }

    private func simulate(_ level: LampLevel) {
        Task {
            await model.simulate(level)
            status = "Recorded use for \"\(String(describing: level))\"."
        }
    }

    private func reset() {
        Task {
            await model.resetAll()
            NightLogStore.deleteAll(in: logContext)
            dismiss()
        }
    }

    // MARK: Pieces

    private func header(_ title: String) -> some View {
        Text(title)
            .font(DS.Shell.ui(.subheadline, weight: .semibold))
            .foregroundStyle(DS.Shell.secondary)
            .textCase(nil)
    }

    private func action(_ title: String, detail: String, symbol: String, enabled: Bool, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .frame(width: 24)
                    .foregroundStyle(enabled ? DS.Shell.sage : DS.Shell.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(DS.Shell.ui(.body))
                        .foregroundStyle(DS.Color.moonlight)
                    Text(detail)
                        .font(DS.Shell.mono(.caption))
                        .foregroundStyle(DS.Shell.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }

    private static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits).locale(Locale(identifier: "en_GB")))
    }

    /// "12m 05s" / "2h 03m 11s"; negative values read as 0.
    private static func countdown(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let (h, m, s) = (total / 3600, (total / 60) % 60, total % 60)
        return h > 0 ? String(format: "%dh %02dm %02ds", h, m, s) : String(format: "%dm %02ds", m, s)
    }
}
