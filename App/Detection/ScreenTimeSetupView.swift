import FamilyControls
import NightstandCore
import SwiftUI

/// Onboarding/settings step that asks for Screen Time permission and lets the player pick which
/// apps and categories count. NEEDS A REAL IPHONE; in the simulator it explains in-app mode instead.
///
/// One quiet screen, in the order the design brief gives (§7): say what is counted and why, ask
/// once, always offer to skip. The line "counts minutes, never what you do" is the whole promise,
/// and it is literally true: Screen Time hands apps opaque tokens, never app names.
struct ScreenTimeSetupView: View {
    /// Called with `true` when Screen Time is authorized and a selection was saved. `false` means
    /// the player left without choosing, and the caller changes nothing.
    var onFinished: (Bool) -> Void
    /// Onboarding embeds this over its own backdrop; Settings presents it on black.
    var paintsBackground = true
    /// Where this is shown, which decides what leaving without a choice means.
    var context: Context = .onboarding

    /// What "not now" amounts to. In onboarding the app keeps time itself ("in-app mode"). Settings
    /// already has a setting, so leaving there keeps it, and the buttons say that instead of
    /// promising a switch they would not make.
    enum Context {
        case onboarding
        case settings
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 30
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17
    @ScaledMetric(relativeTo: .callout) private var skipSize: CGFloat = 16

    @State private var selection = FamilyActivitySelection()
    @State private var showsPicker = false
    @State private var step: Step = .asking
    @State private var isWorking = false
    @State private var lampIsLit = false

    /// What the screen is saying right now. Every one of them is gentle and none is a dead end.
    private enum Step: Equatable {
        case asking
        /// The player closed the picker without choosing anything.
        case needsAPick
        /// Face ID / passcode was cancelled, or access was declined.
        case declined
        /// Screen Time can't run here (restricted, no entitlement in this build…).
        case unavailable
    }

    var body: some View {
        ZStack {
            if paintsBackground { DS.Color.night.ignoresSafeArea() }
            #if targetEnvironment(simulator)
            simulatorBody
            #else
            deviceBody
            #endif
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard !lampIsLit else { return }
            if reduceMotion { lampIsLit = true } else { withAnimation(DS.Motion.lampUp.delay(0.15)) { lampIsLit = true } }
        }
    }

    // MARK: Simulator

    private var simulatorBody: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 0)
            SetupLampGlow(isLit: lampIsLit)
            VStack(spacing: 12) {
                Text("Screen Time needs a real iPhone.")
                    .font(DS.Font.title(titleSize))
                    .accessibilityAddTraits(.isHeader)
                Text("Here, a practice detector keeps watch instead. You can stage a glance or a restless night from the debug menu.")
                    .font(DS.Font.story(bodySize))
                    .foregroundStyle(DS.Color.mist)
            }
            .foregroundStyle(DS.Color.moonlight)
            .multilineTextAlignment(.center)
            Spacer(minLength: 0)
            SetupPrimaryButton(title: "Continue") { onFinished(false) }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(maxWidth: 520)
    }

    // MARK: Device

    private var deviceBody: some View {
        ScrollView {
            VStack(spacing: 28) {
                SetupLampGlow(isLit: lampIsLit)
                    .padding(.top, 32)

                VStack(spacing: 14) {
                    Text("Nightstand counts minutes, never what you do.")
                        .font(DS.Font.title(titleSize))
                        .foregroundStyle(DS.Color.moonlight)
                        .accessibilityAddTraits(.isHeader)
                    Text(message)
                        .font(DS.Font.story(bodySize))
                        .foregroundStyle(DS.Color.mist)
                }
                .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 16) {
                    SetupPromiseRow(symbol: "square.grid.2x2", text: "Pick apps, or whole categories.")
                    SetupPromiseRow(symbol: "lock", text: "It all stays on your iPhone.")
                    SetupPromiseRow(symbol: "iphone.gen3", text: "It also notices if the phone sat still.")
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                SetupPrimaryButton(title: primaryTitle, isBusy: isWorking, action: primaryTapped)
                // In Settings the primary button already is the way out when Screen Time can't run.
                if !(context == .settings && step == .unavailable) {
                    Button(skipTitle) { onFinished(false) }
                        .font(DS.Font.label(skipSize))
                        .foregroundStyle(DS.Color.mist)
                        .frame(minHeight: 44)
                        .disabled(isWorking)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .background(paintsBackground ? DS.Color.night : .clear)
        }
        .familyActivityPicker(headerText: "Which apps pull you out of the night?", isPresented: $showsPicker, selection: $selection)
        .onChange(of: showsPicker) { _, isShowing in
            if !isShowing { Task { await pickerClosed() } }
        }
        .task {
            // Coming back to change the choice: start from what was saved.
            if let saved = ScreenTimeSelectionStore(directory: AppModel.shared.store.directory).load() { selection = saved }
        }
    }

    private var isAuthorized: Bool { AuthorizationCenter.shared.authorizationStatus == .approved }

    private var message: String {
        switch (step, context) {
        case (.asking, _): "Choose the apps that would pull you out of the night. The lamp only hears how long they're open."
        case (.needsAPick, _): "Pick at least one app or category, so the lamp has something to listen for."
        case (.declined, .onboarding): "That's all right. You can try again, or Nightstand can keep time in the app instead."
        case (.declined, .settings): "That's all right. You can try again, or leave things as they are."
        case (.unavailable, .onboarding): "Screen Time isn't available on this iPhone right now. In-app mode works just as well."
        case (.unavailable, .settings): "Screen Time isn't available on this iPhone right now. Nothing has changed."
        }
    }

    /// The quiet way out below the main button.
    private var skipTitle: String {
        switch context {
        case .onboarding: "Skip — use in-app mode"
        case .settings: "Keep current setting"
        }
    }

    private var primaryTitle: String {
        switch step {
        case .unavailable: context == .onboarding ? "Use in-app mode" : "Keep current setting"
        case .declined: "Try again"
        case .needsAPick: "Choose apps"
        case .asking: isAuthorized ? "Choose apps" : "Continue"
        }
    }

    // MARK: Actions

    private func primaryTapped() {
        if step == .unavailable { onFinished(false); return }
        Task { await askThenPick() }
    }

    private func askThenPick() async {
        isWorking = true
        defer { isWorking = false }
        if !isAuthorized {
            do {
                // The system asks for Face ID or the passcode here.
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            } catch let error as FamilyControlsError {
                step = error == .authorizationCanceled ? .declined : .unavailable
                return
            } catch {
                step = .unavailable
                return
            }
        }
        guard isAuthorized else { step = .declined; return }
        showsPicker = true
    }

    /// The picker sheet went away: keep the choice if there is one.
    private func pickerClosed() async {
        guard selection.namesAnything else {
            step = .needsAPick
            return
        }
        isWorking = true
        defer { isWorking = false }
        let model = AppModel.shared
        do {
            try ScreenTimeSelectionStore(directory: model.store.directory).save(selection)
        } catch {
            step = .unavailable
            return
        }
        // The motion question comes now, while the reason is on screen, so it never lands on a
        // morning. Declining it costs nothing: stillness is only a flourish in the story.
        await MotionStillness.requestAccess()
        // Rebuilds the detector so tonight already uses Screen Time, not after the next launch.
        model.updatePreferences { $0.screenTimeConfigured = true }
        onFinished(true)
    }
}

// MARK: - Pieces

/// A small lit lamp. Lamp gold is reserved for light, and this is one.
private struct SetupLampGlow: View {
    var isLit: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [DS.Color.lamp.opacity(0.42), DS.Color.lamp.opacity(0)],
                                     center: .center, startRadius: 4, endRadius: 64))
                .frame(width: 128, height: 128)
            Circle()
                .fill(DS.Color.lamp)
                .frame(width: 22, height: 22)
        }
        .opacity(isLit ? 1 : 0.15)
        .accessibilityHidden(true)
    }
}

private struct SetupPromiseRow: View {
    @ScaledMetric(relativeTo: .callout) private var textSize: CGFloat = 16
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium, design: .rounded))
                .foregroundStyle(DS.Color.mist)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(text)
                .font(DS.Font.label(textSize))
                .foregroundStyle(DS.Color.moonlight)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Moonlight on black, not lamp gold: gold stays for light.
private struct SetupPrimaryButton: View {
    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 18
    let title: String
    var isBusy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(isBusy ? 0 : 1)
                if isBusy { ProgressView().tint(DS.Color.night) }
            }
            .font(DS.Font.label(titleSize, weight: .semibold))
            .foregroundStyle(DS.Color.night)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(DS.Color.moonlight, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }
}
