import SwiftUI
import NightstandCore

/// Settings: the player's window, how nights are scored, sensory feedback, Screen Time and, tucked
/// under Advanced, the detector mode and the debug menu.
struct SettingsView: View {

    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    /// The schedule being edited. nil means "show what is saved". An invalid draft stays on screen
    /// (so the dial doesn't snap back under the player's finger) but is never saved.
    @State private var draft: SleepSchedule?
    @State private var showsTips = false
    @State private var showsScreenTimeSetup = false
    /// nil until first asked; see `screenTime`.
    @State private var screenTimeStatus: ScreenTimeStatus?
    @State private var dialIsDragging = false

    private var preferences: Preferences { model.state.preferences }
    private var lampIsLit: Bool { model.state.activeNight != nil }

    var body: some View {
        NavigationStack {
            List {
                scheduleSection
                reminderSection
                standBySection
                scoringSection
                feelSection
                screenTimeSection
                if model.allowsDebugTools { advancedSection }
                supportSection
                aboutSection
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(dialIsDragging)
            .background(DS.Shell.paper.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(DS.Shell.paper, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { commitSchedule(); dismiss() }
                        .font(DS.Shell.ui(.body, weight: .semibold))
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(DS.Shell.sage)
        // Save the window half a second after the last change, so dragging the dial doesn't
        // rewrite the shared state (and reload every widget) on every step.
        .task(id: draft) {
            guard draft != nil else { return }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            commitSchedule()
        }
        .onDisappear { commitSchedule() }
        .sheet(isPresented: $showsScreenTimeSetup, onDismiss: refreshScreenTime) {
            screenTimeSheet.dynamicTypeSize(...DS.largestText)
        }
        .sheet(isPresented: $showsTips) { TipJarView().dynamicTypeSize(...DS.largestText) }
        #if DEBUG
        .task { if Showcase.screen == "tips" { showsTips = true } }
        #endif
        .onAppear(perform: refreshScreenTime)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshScreenTime() }
        }
    }

    // MARK: Sections

    private var scheduleSection: some View {
        Section {
            ScheduleEditor(schedule: scheduleBinding, haptics: preferences.hapticsEnabled, isDragging: $dialIsDragging)
                .padding(.vertical, 8)
                .listRowBackground(SwiftUI.Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
        } header: {
            header("Your night")
        } footer: {
            Text(lampIsLit
                 ? "The lamp is lit tonight, so changes begin from the next night."
                 : "The lamp keeps watch over this window every night.")
                .font(DS.Shell.ui(.footnote, weight: .regular))
        }
    }

    /// The opt-in nudge at bedtime (D-26). Turning it on asks iOS; if iOS says no, say where.
    private var reminderSection: some View {
        Section {
            Toggle(isOn: reminderBinding) {
                rowLabel("Bedtime reminder", detail: reminderDetail)
            }
            if model.reminderPermission == .denied, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                Link("Allow notifications in Settings", destination: url)
                    .font(DS.Shell.ui(.body))
            }
        }
        .listRowBackground(DS.Shell.card)
    }

    private var reminderDetail: String {
        if model.reminderPermission == .denied { return "Notifications are off for Nightstand." }
        guard let next = model.nextReminderTime else { return "A quiet note when the lamp is ready." }
        return "A quiet note at \(next.formatted(date: .omitted, time: .shortened)) when the lamp is ready."
    }

    private var scoringSection: some View {
        Section {
            ScoringExplainer()
                .padding(.vertical, 6)
        } header: {
            header("How nights are scored")
        }
        .listRowBackground(DS.Shell.card)
    }

    private var feelSection: some View {
        Section {
            Toggle(isOn: soundBinding) {
                rowLabel("Sound", detail: "A soft bell when the lamp is lit, a swell at sunrise.")
            }
            Toggle(isOn: hapticsBinding) {
                rowLabel("Haptics", detail: "Gentle taps at the big moments.")
            }
        } header: {
            header("Feel")
        }
        .listRowBackground(DS.Shell.card)
    }

    /// StandBy is the main way to see the lamp; this says whether iOS will show it, and how.
    private var standBySection: some View {
        Section {
            HStack(spacing: 12) {
                Circle()
                    .fill(model.liveActivitiesEnabled ? DS.Shell.sage : DS.Shell.hairline)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                Text(model.liveActivitiesEnabled ? "Live Activities are on. The lamp can appear in StandBy."
                                                 : "Live Activities are off, so StandBy can't show the lamp.")
                    .font(DS.Shell.ui(.subheadline))
                    .foregroundStyle(DS.Color.moonlight)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if !model.liveActivitiesEnabled, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Turn on in Settings", destination: url)
                    .font(DS.Shell.ui(.body))
            }
            ForEach(StandByGuide.steps, id: \.self) { step in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: step.symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.Color.moonlight)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.text).font(DS.Shell.ui(.subheadline)).foregroundStyle(DS.Color.moonlight)
                        if let detail = step.detail {
                            Text(detail).font(DS.Shell.ui(.footnote, weight: .regular)).foregroundStyle(DS.Shell.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            header("StandBy")
        } footer: {
            Text("\(StandByGuide.turnOn) \(StandByGuide.widgetTip)")
                .font(DS.Shell.ui(.footnote, weight: .regular))
        }
        .listRowBackground(DS.Shell.card)
    }

    private var screenTimeSection: some View {
        let row = screenTimeRow
        return Section {
            HStack(spacing: 12) {
                Circle()
                    .fill(row.isOn ? DS.Shell.sage : DS.Shell.hairline)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                Text(row.text)
                    .font(DS.Shell.ui(.subheadline))
                    .foregroundStyle(DS.Color.moonlight)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            Button(row.action) {
                showsScreenTimeSetup = true
            }
            .font(DS.Shell.ui(.body))
        } header: {
            header("Screen Time")
        } footer: {
            Text(screenTimeNote)
                .font(DS.Shell.ui(.footnote, weight: .regular))
        }
        .listRowBackground(DS.Shell.card)
    }

    private var advancedSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                rowLabel("Phone-use detector", detail: nil)
                Picker("Phone-use detector", selection: detectorBinding) {
                    Text("Automatic").tag(DetectorMode.automatic)
                    Text("Simulated").tag(DetectorMode.simulated)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(.vertical, 4)

            Toggle(isOn: debugMenuBinding) {
                rowLabel("Show debug menu", detail: nil)
            }
            if preferences.showsDebugMenu {
                Button("Open debug menu") { router.swap(to: .debug) }
                    .font(DS.Shell.ui(.body))
            }
        } header: {
            header("Advanced")
        } footer: {
            Text("Automatic uses Screen Time on a real iPhone. Simulated lets you trigger the lamp yourself from the debug menu.")
                .font(DS.Shell.ui(.footnote, weight: .regular))
        }
        .listRowBackground(DS.Shell.card)
    }

    /// Optional tips (D-27). Nothing is unlocked by them.
    private var supportSection: some View {
        Section {
            Button {
                showsTips = true
            } label: {
                HStack {
                    Text("Support the keeper").foregroundStyle(DS.Color.moonlight)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DS.Shell.secondary)
                }
                .contentShape(Rectangle())
            }
            .font(DS.Shell.ui(.body))
        }
        .listRowBackground(DS.Shell.card)
    }

    private var aboutSection: some View {
        Section {
            Button {
                router.swap(to: .log)
            } label: {
                HStack {
                    Text("Keeper's log").foregroundStyle(DS.Color.moonlight)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DS.Shell.secondary)
                }
                .contentShape(Rectangle())
            }
            .font(DS.Shell.ui(.body))
            ForEach(AppLinks.aboutRows, id: \.self) { row in
                Link(destination: row.url) {
                    HStack {
                        Text(row.title).foregroundStyle(DS.Color.moonlight)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DS.Shell.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .font(DS.Shell.ui(.body))
            }
        } footer: {
            Text(versionText)
                .font(DS.Shell.ui(.footnote, weight: .regular))
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 12)
        }
        .listRowBackground(DS.Shell.card)
    }

    // MARK: Screen Time

    /// Where Screen Time really stands, asked of the system rather than read from a preference that
    /// access revoked in the Settings app would leave stale. Cached in `screenTimeStatus` and asked
    /// again whenever it can have changed (appearing, coming back to the app, closing the setup sheet).
    private var screenTime: ScreenTimeStatus {
        screenTimeStatus ?? DetectorFactory.screenTimeStatus(store: model.store)
    }

    private func refreshScreenTime() {
        screenTimeStatus = DetectorFactory.screenTimeStatus(store: model.store)
    }

    /// The status row: a dot, one line, and the one button that fits.
    private var screenTimeRow: (isOn: Bool, text: String, action: String) {
        switch screenTime {
        case .ready where preferences.detectorMode == .simulated && model.allowsDebugTools:
            (false, "Ready, but the simulated detector is chosen below", "Change apps")
        case .ready:
            (true, "On, watching the apps you chose", "Change apps")
        case .nothingChosen:
            (false, "Allowed, but no apps are chosen yet", "Choose apps")
        case .notAllowed:
            (false, preferences.screenTimeConfigured ? "Off, access was turned off in the Settings app" : "Off, the lamp won't notice phone use",
             "Set up Screen Time")
        case .simulator:
            (false, "Not available in the Simulator, a practice detector keeps watch", "About Screen Time")
        }
    }

    private var screenTimeSheet: some View {
        NavigationStack {
            ScreenTimeSetupView(onFinished: { configured in
                // Re-opening setup and backing out must not switch off a working selection; Screen
                // Time access is revoked in the system Settings app, not here.
                if configured { model.updatePreferences { $0.screenTimeConfigured = true } }
                showsScreenTimeSetup = false
            }, context: .settings)
            .navigationTitle("Screen Time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showsScreenTimeSetup = false }
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(DS.Shell.sage)
    }

    // MARK: Bindings

    private var scheduleBinding: Binding<SleepSchedule> {
        Binding(get: { draft ?? model.state.schedule }, set: { draft = $0 })
    }

    private var soundBinding: Binding<Bool> {
        Binding(get: { preferences.soundEnabled }, set: { v in model.updatePreferences { $0.soundEnabled = v } })
    }

    private var hapticsBinding: Binding<Bool> {
        Binding(get: { preferences.hapticsEnabled }, set: { v in model.updatePreferences { $0.hapticsEnabled = v } })
    }

    private var reminderBinding: Binding<Bool> {
        Binding(get: { preferences.bedtimeReminder }, set: { on in Task { await model.setBedtimeReminder(on) } })
    }

    private var detectorBinding: Binding<DetectorMode> {
        Binding(get: { preferences.detectorMode }, set: { v in model.updatePreferences { $0.detectorMode = v } })
    }

    private var debugMenuBinding: Binding<Bool> {
        Binding(get: { preferences.showsDebugMenu }, set: { v in model.updatePreferences { $0.showsDebugMenu = v } })
    }

    // MARK: Actions

    /// Saves the draft if it is a valid window that differs from what is stored. The active night
    /// carries its own window, so this only ever affects the next night.
    private func commitSchedule() {
        guard let draft, draft.isValid, draft != model.state.schedule else { return }
        model.updateSchedule(draft)
    }

    // MARK: Pieces

    private func header(_ title: String) -> some View {
        Text(title)
            .font(DS.Shell.ui(.subheadline, weight: .semibold))
            .foregroundStyle(DS.Shell.secondary)
            .textCase(nil)
    }

    private func rowLabel(_ title: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(DS.Shell.ui(.body))
                .foregroundStyle(DS.Color.moonlight)
            if let detail {
                Text(detail)
                    .font(DS.Shell.ui(.footnote, weight: .regular))
                    .foregroundStyle(DS.Shell.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var screenTimeNote: String {
        #if targetEnvironment(simulator)
        "Screen Time only runs on a real iPhone, so it can't be set up in the Simulator. Nightstand counts minutes, never what you do."
        #else
        "Needs your permission. Nightstand counts minutes, never what you do."
        #endif
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "Nightstand \(version) (\(build))"
    }
}
