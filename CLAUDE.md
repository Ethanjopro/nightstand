# Nightstand

An iOS 18 SwiftUI app: a lighthouse game that rewards phone-free nights, shown in StandBy through a
Live Activity. Start with [PLAN.md](PLAN.md) (status, the Stage 2 device checklist) and
[DECISIONS.md](DECISIONS.md) (why things are the way they are; per-area detail in `docs/decisions/`).

## Commands
```bash
cd Packages/NightstandKit && swift test              # Core + Scenes tests on macOS, seconds
xcodebuild -scheme Nightstand -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test   # + app tests
xcodebuild -scheme "Nightstand Device" -destination 'generic/platform=iOS Simulator' build     # Screen Time config
cd Packages/NightstandKit && swift run SceneRenderer # every scene → renders/*.png, plus the audits
xcodegen generate                                    # after editing project.yml; commit the regenerated project
scripts/showcase.sh build/review [content-size]      # every screen, no taps (DEBUG showcase, throwaway store)
scripts/app-store-screenshots.sh                     # 6.9″ App Store set → build/appstore/
```
- If a hosted test run fails with "Application failed preflight checks (Busy)", the Simulator wasn't
  fully booted: `xcrun simctl bootstatus <udid> -b`, then rerun.
- In the app, the debug menu (bug icon on Home) plays a whole night in 8 minutes (fast-forward:
  1 min = 1 h), triggers flicker/dim/dark, jumps to morning, resets everything, and opens the
  surface gallery (every widget and Live Activity view, with a red night-mode toggle).
- StandBy doesn't exist in the Simulator; lock it (⌘L) to see the Live Activity on the Lock Screen.
- Simulator touches from tools are unreliable inside sheets (they dismiss them); open screens with
  `-showcase <fresh|grown|dusk|morning|night> -screen <settings|world|log|tips|onboarding step>` instead
  (`dusk` puts bedtime an hour away, for filming the lighting at dusk). With a night lit,
  `xcrun simctl openurl <udid> nightstand://debug/lamp/<flicker|dim|dark>` changes the lamp
  (DEBUG builds only).

## Layout and who may link what
- `Packages/NightstandKit/Sources/NightstandCore`: rules, models, constants (`GameConstants.swift`),
  the App Group store, story tables, and Live Activity attributes. No UI. It is linked by the app,
  the widgets **and the monitor extension**.
- `NightstandScenes`: all art (SwiftUI shapes). App and widgets only.
- `App/` (`AppModel` is the single source of truth), `Widgets/`, `Shared/` (compiled into both the
  app and the widgets: the intent and all widget/Live Activity views), `Monitor/`
  (DeviceActivityMonitor).
- Tests: `Packages/NightstandKit/Tests/*` (Swift Testing) and `AppTests/` (hosted app tests with
  fakes for the Live Activity, clock, detector and stillness).
- Folders are Xcode synced folders, so new files are picked up without touching the project.

## Rules that must not break
- **Living painting (D-02).** In `.still` rendering (widgets and Live Activity), motion comes only
  from the `LivingPainting.swift` primitives and system text: `Text(.currentDate, format:)` and
  Foundation format styles. Never use custom `FormatStyle`/`ProgressViewStyle` types, `Canvas`,
  `TimelineView` or `drawingGroup` there: the system renderer can't decode app types and blanks the
  view. Re-check on the Simulator Lock Screen after changing anything in `.still`.
- **Red night mode.** `NightContrastAudit` checks must pass (they are tests). Pick night colours by
  their grey value; lamp gold is for light only.
- **Saves are forever.** Every persisted field needs a default in the tolerant decoders
  (`GameState.swift`, `WorldProgress` in `Night.swift`) and a case in `SaveFormatTests`. Never let
  progress silently reset; unreadable files are backed up by `SharedStore`.
- **Gentle rules.** Nothing built is ever removed, a ship is delayed and never lost, and only the
  player's own window counts. Thresholds live in `GameConstants.swift`; keep the property tests green.
- **Core changes are additive** and come with tests.
- **Monitor extension.** It has a ~6 MB memory ceiling: Foundation, DeviceActivity and Core only.
  No SwiftUI, no Scenes, no WidgetKit.
- **App lifecycle.** `refresh()` is single-flight, and resolving is idempotent per night. Every
  side effect (ending a Live Activity, pruning ledgers, logging) is scoped to that night. Keep the
  `AppTests` race tests green.
- **One `onOpenURL` handler**, in `RootView`.
- **Fast-forward nights** compress everything time-based (graces, delays) by
  `GameConstants.fastForwardScale`; use `night.timeScale`.
- **Copy** is short, warm and never scolding ("A new run begins.", not "streak lost").
- **Release builds** never show debug tools to App Store players (`AppModel.allowsDebugTools`,
  D-25). Text scales with Dynamic Type up to `DS.largestText`; apply it to every new sheet.

## Not testable here
Screen Time, CoreMotion, StandBy overnight, and tapping the widget and Control Center buttons need a
real iPhone and the "Nightstand Device" scheme. See PLAN.md → Stage 2.
