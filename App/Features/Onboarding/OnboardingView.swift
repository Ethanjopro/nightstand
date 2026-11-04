import SwiftUI
import NightstandCore
import NightstandScenes

/// First launch, in four short screens (design brief §7; HIG: fast, optional, teach by showing):
///
/// 1. **The lamp lights itself.** Only the name and one line.
/// 2. **Your window.** Bedtime and wake, and the one idea the game rests on: success is measured
///    against *your* window. Sound and haptics are eased in here, before play begins.
/// 3. **Set it on its side.** A picture of the phone on its charger, and three steps.
/// 4. **Screen Time.** Why the lamp needs it, with a way out: in-app mode.
///
/// Nothing is saved until the last screen, except Sound and Haptics (they take effect immediately so
/// the player can feel what they are choosing).
struct OnboardingView: View {

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step: Int, CaseIterable {
        case welcome, window, standBy, screenTime
    }

    @State private var step: Step = {
        #if DEBUG
        // Showcase launches open a later page directly (`-showcase fresh -screen standBy`).
        if let screen = Showcase.screen, let step = Step.allCases.first(where: { "\($0)" == screen }) { return step }
        #endif
        return .welcome
    }()
    @State private var movingForward = true
    @State private var schedule = SleepSchedule()

    var body: some View {
        ZStack {
            background

            switch step {
            case .welcome:
                WelcomePage(onBegin: { go(to: .window) })
                    .transition(pageTransition)
            case .window:
                WindowPage(schedule: $schedule, onContinue: { go(to: .standBy) })
                    .transition(pageTransition)
            case .standBy:
                StandByPage(onContinue: { go(to: .screenTime) })
                    .transition(pageTransition)
            case .screenTime:
                ScreenTimePage(onFinished: finish(screenTimeConfigured:))
                    .transition(pageTransition)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if step != .welcome { topBar.transition(.opacity) }
        }
        .preferredColorScheme(.dark)
        .tint(DS.Shell.sage)
    }

    // MARK: Chrome

    /// Black behind the welcome scene; a quiet room with a faint warm halo (as if from a lamp above
    /// the page) behind the setup screens, so the lamp stays the only warm thing.
    private var background: some View {
        ZStack {
            DS.Shell.paper
            RadialGradient(colors: [DS.Color.lamp.opacity(step == .welcome ? 0 : 0.09), .clear],
                           center: .top, startRadius: 0, endRadius: 460)
        }
        .ignoresSafeArea()
        .animation(DS.Motion.gentle, value: step)
    }

    private var topBar: some View {
        HStack {
            Button { go(to: Step(rawValue: step.rawValue - 1) ?? .welcome) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(DS.Shell.secondary)
            .accessibilityLabel("Back")

            Spacer()
            progressDots
            Spacer()

            // Keeps the dots centred.
            SwiftUI.Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 8)
    }

    private var progressDots: some View {
        HStack(spacing: 7) {
            ForEach(Step.allCases, id: \.rawValue) { dot in
                Capsule()
                    .fill(dot == step ? DS.Color.moonlight : DS.Shell.hairline)
                    .frame(width: dot == step ? 18 : 6, height: 6)
            }
        }
        .animation(DS.Motion.gentle, value: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
    }

    private var pageTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: movingForward ? 28 : -28)),
            removal: .opacity.combined(with: .offset(x: movingForward ? -28 : 28))
        )
    }

    // MARK: Actions

    private func go(to next: Step) {
        movingForward = next.rawValue > step.rawValue
        withAnimation(DS.Motion.gentle) { step = next }
    }

    /// The last step: remember what Screen Time did, save the window, and hand over to the game.
    /// The root view swaps to the home screen as soon as `hasOnboarded` flips.
    private func finish(screenTimeConfigured configured: Bool) {
        model.updatePreferences { $0.screenTimeConfigured = configured }
        model.completeOnboarding(schedule: schedule)
    }
}

// MARK: - 1 · The lamp lights itself

private struct WelcomePage: View {
    var onBegin: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false
    @State private var showsTitle = false
    @State private var showsLine = false
    @State private var showsButton = false
    /// One moment for the scene's voyage, so re-rendering doesn't hand the art a new configuration.
    @State private var now = Date()

    var body: some View {
        ZStack {
            // The unlit scene is always there; the lit one fades in over it, so the lamp visibly
            // catches regardless of how the scene itself animates between lamp levels.
            Group {
                scene(lamp: .dark)
                scene(lamp: .steady).opacity(lit ? 1 : 0)

                // Keeps the words legible over whatever the art does at the bottom of the frame.
                LinearGradient(colors: [.clear, SwiftUI.Color.black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                    .allowsHitTesting(false)
            }
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                VStack(spacing: 12) {
                    Text("Nightstand")
                        .font(DS.Shell.serif(.largeTitle))
                        .foregroundStyle(DS.Color.moonlight)
                        .opacity(showsTitle ? 1 : 0)
                    Text("Put your phone down. The lamp keeps watch.")
                        .font(DS.Shell.serif(.title3, weight: .regular))
                        .foregroundStyle(DS.Color.moonlight.opacity(0.82))
                        .multilineTextAlignment(.center)
                        .opacity(showsLine ? 1 : 0)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 36)
                .accessibilityElement(children: .combine)

                Button("Begin", action: onBegin)
                    .buttonStyle(ShellPillButtonStyle())
                    .padding(.horizontal, 28)
                    .padding(.bottom, 16)
                    .opacity(showsButton ? 1 : 0)
                    .allowsHitTesting(showsButton)
            }
        }
        .task { await lightTheLamp() }
    }

    private func scene(lamp: LampLevel) -> some View {
        NightSceneView(NightSceneConfiguration(
            world: .empty, lamp: lamp,
            voyage: now.addingTimeInterval(-2 * 3600)...now.addingTimeInterval(6 * 3600),
            wake: now.addingTimeInterval(6 * 3600),
            clock: .hidden, rendering: reduceMotion ? .snapshot : .animated))
        .accessibilityHidden(true)
    }

    /// The lamp first, then the words, then the way in. With Reduce Motion everything is simply there.
    private func lightTheLamp() async {
        if reduceMotion {
            lit = true; showsTitle = true; showsLine = true; showsButton = true
            return
        }
        try? await Task.sleep(for: .milliseconds(600))
        withAnimation(.easeOut(duration: 1.6)) { lit = true }
        try? await Task.sleep(for: .milliseconds(1500))
        withAnimation(.easeOut(duration: 0.9)) { showsTitle = true }
        try? await Task.sleep(for: .milliseconds(650))
        withAnimation(.easeOut(duration: 0.9)) { showsLine = true }
        try? await Task.sleep(for: .milliseconds(600))
        withAnimation(.easeOut(duration: 0.6)) { showsButton = true }
    }
}

// MARK: - 2 · Your window

private struct WindowPage: View {
    @Environment(AppModel.self) private var model
    @Binding var schedule: SleepSchedule
    var onContinue: () -> Void
    @State private var dialIsDragging = false

    var body: some View {
        OnboardingScroll(button: "Continue", enabled: schedule.isValid, scrollLocked: dialIsDragging, action: onContinue) {
            VStack(spacing: 26) {
                PageHeader(title: "Your night",
                           line: "A good night is the lamp burning through your window, and nothing more.")

                ScheduleEditor(schedule: $schedule, haptics: model.state.preferences.hapticsEnabled, dialSize: 230,
                               isDragging: $dialIsDragging)

                feel
            }
        }
    }

    /// Sound and haptics are offered before play begins (Pine Hearts, ADA 2026 Inclusivity: ease
    /// sensory feedback up front). A tick plays when one is switched on, so it can be tried.
    private var feel: some View {
        VStack(spacing: 0) {
            toggleRow("Sound", symbol: "speaker.wave.2.fill", isOn: soundBinding)
            Divider().overlay(DS.Shell.hairline).padding(.leading, 52)
            toggleRow("Haptics", symbol: "hand.tap.fill", isOn: hapticsBinding)
            Divider().overlay(DS.Shell.hairline).padding(.leading, 52)
            toggleRow("Remind me at bedtime", symbol: "bell.fill", isOn: reminderBinding)
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DS.Shell.card))
    }

    private func toggleRow(_ title: String, symbol: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Label {
                Text(title).font(DS.Shell.ui(.body)).foregroundStyle(DS.Color.moonlight)
            } icon: {
                Image(systemName: symbol).foregroundStyle(DS.Shell.secondary).frame(width: 24)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var soundBinding: Binding<Bool> {
        Binding(get: { model.state.preferences.soundEnabled },
                set: { on in
                    model.updatePreferences { $0.soundEnabled = on }
                    if on { Feel.tick() }
                })
    }

    /// Opt-in; turning it on asks iOS for notifications there and then.
    private var reminderBinding: Binding<Bool> {
        Binding(get: { model.state.preferences.bedtimeReminder },
                set: { on in Task { await model.setBedtimeReminder(on) } })
    }

    private var hapticsBinding: Binding<Bool> {
        Binding(get: { model.state.preferences.hapticsEnabled },
                set: { on in
                    model.updatePreferences { $0.hapticsEnabled = on }
                    if on { Feel.tick() }
                })
    }
}

// MARK: - 3 · Set it on its side

private struct StandByPage: View {
    var onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = 0

    private let steps = StandByGuide.steps

    var body: some View {
        OnboardingScroll(button: "Continue", enabled: true, scrollLocked: false, action: onContinue) {
            VStack(spacing: 26) {
                PageHeader(title: "A light on your nightstand", line: nil)

                StandByMock()
                    .scaleEffect(0.96)
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(spacing: 16) {
                            Image(systemName: step.symbol)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(DS.Color.moonlight)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(DS.Shell.card))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(step.text)
                                    .font(DS.Shell.serif(.title3, weight: .regular))
                                    .foregroundStyle(DS.Color.moonlight)
                                if let detail = step.detail {
                                    Text(detail)
                                        .font(DS.Shell.ui(.footnote, weight: .regular))
                                        .foregroundStyle(DS.Shell.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .opacity(index < revealed ? 1 : 0)
                        .offset(y: index < revealed || reduceMotion ? 0 : 8)
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 10) {
                    Text(StandByGuide.turnOn)
                    Text(StandByGuide.alwaysOn)
                    Text(StandByGuide.noStand)
                }
                .font(DS.Shell.ui(.footnote, weight: .regular))
                .foregroundStyle(DS.Shell.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task { await revealSteps() }
    }

    /// The three steps arrive one after another, like the phone being set down.
    private func revealSteps() async {
        if reduceMotion { revealed = steps.count; return }
        try? await Task.sleep(for: .milliseconds(450))
        for _ in steps {
            withAnimation(.easeOut(duration: 0.5)) { revealed += 1 }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }
}

// MARK: - 4 · Screen Time

private struct ScreenTimePage: View {
    var onFinished: (Bool) -> Void

    var body: some View {
        // The detection pass owns this page: its own title and promises, authorization, the app
        // picker, and in the Simulator an explanation of in-app mode. A header here said it all
        // twice (two headlines, two "choose the apps", two "stays on your iPhone"). It reports
        // back once, with whether Screen Time is set up, and offers its own "Skip — use in-app mode".
        ScreenTimeSetupView(onFinished: onFinished, paintsBackground: false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Shared page furniture

private struct PageHeader: View {
    var title: String
    var line: String?

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .font(DS.Shell.serif(.title, weight: .semibold))
                .foregroundStyle(DS.Color.moonlight)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let line {
                Text(line)
                    .font(DS.Shell.serif(.callout, weight: .regular))
                    .foregroundStyle(DS.Shell.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A scrolling page with its button pinned to the bottom, so large text sizes never push the way
/// forward off screen.
private struct OnboardingScroll<Content: View>: View {
    var button: LocalizedStringKey
    var enabled: Bool
    /// Holds the page still while a dial handle is being dragged.
    var scrollLocked: Bool
    var action: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            content
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDisabled(scrollLocked)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(button, action: action)
                .buttonStyle(ShellPillButtonStyle())
                .disabled(!enabled)
                .padding(.horizontal, 28)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background(
                    LinearGradient(colors: [DS.Shell.paper.opacity(0), DS.Shell.paper.opacity(0.95)],
                                   startPoint: .top, endPoint: .center)
                        .ignoresSafeArea()
                )
        }
    }
}
