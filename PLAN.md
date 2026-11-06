# Nightstand — Build Plan & Status

Stage 1 was built entirely in the iOS Simulator. Anything marked **🔶 needs real iPhone** is written
and compiles against the device SDK, but can only be exercised on a device (Stage 2).

## Stage 1 — build the app

| # | Item | Status | Where |
|---|---|---|---|
| 1 | Xcode project, targets (app, widgets + Live Activity, DeviceActivityMonitor), App Group, shared state | ✅ | `project.yml`, `NightstandCore/Store` |
| 2 | Game rules and unit tests | ✅ 101 tests (Core, Scenes, app lifecycle) | `NightstandCore/Rules`, `Packages/NightstandKit/Tests/`, `AppTests/` |
| 3 | Art: night scene, morning scene, world growth stages | ✅ | `NightstandScenes/Art` · [art.md](docs/decisions/art.md) |
| 4 | Live Activity with the time built in | ✅ verified on Simulator Lock Screen | `Shared/Surfaces/ActivityViews.swift` · [surfaces.md](docs/decisions/surfaces.md) |
| 5 | Schedule settings and the "Light the lamp" intent (widget button, Shortcuts, Control Center) | ✅ | `App/Features/Settings`, `Shared/LightTheLampIntent.swift`, `App/Intents` |
| 6 | Detection protocol, simulated detector, debug menu | ✅ | `NightstandCore/Detection`, `App/Features/Debug` · [shell.md](docs/decisions/shell.md) |
| 7 | Morning summary, streaks, world growth | ✅ | `App/Features/Morning`, `App/Features/World` · [experience.md](docs/decisions/experience.md) |
| 8 | Widgets, in-app mode, onboarding | ✅ | `Widgets/`, `App/Features/Night`, `App/Features/Onboarding` |
| 9 | ScreenTimeDetector and CoreMotion | ✅ written · 🔶 needs real iPhone | `App/Detection`, `Monitor/` · [detection.md](docs/decisions/detection.md) |

### Verified in the Simulator (iPhone 17 Pro, iOS 26.3)
- `xcodebuild test`: all Core, Scenes and app tests pass (save format, red-mode contrast, render smoke, lifecycle races). The **Nightstand** and **Nightstand Device** schemes build, and the device SDK build compiles.
- **Onboarding → home → light the lamp**: a fast-forward night opens in-app night mode with the simulated clock.
- **Lock Screen Live Activity, with no updates from the app:**
  - the clock ticks;
  - "Lamp lit 3h 12m" counts up;
  - the ship's running light glides toward port;
  - the docked ship appears at the arrival time;
  - the lamp dims after the debug "Lamp dims" event.
- **Morning ceremony**: the sunrise plays, then the "While you slept" card; "Good morning" returns home with the world grown.
- **Surface gallery**: every widget family and Live Activity presentation, in colour and red night mode.
- **Hold-to-light**: ring, haptics, synthesized bell, beam, then into the night, with no audio-session errors.
- **Every debug-menu path**: flicker/dim/dark; jump to morning (clear, late and waiting-offshore cards); "End the night" with its confirmation; reset all state back to onboarding.
- **Keeper's Log** (SwiftData) records each night. **World view**, **Settings** ("8 hours", scoring explainer) and the Lock Screen's "The Marigold reached port" after arrival all checked.
- **Not tapped in the Simulator:** the widget's interactive "Light the lamp" button and the Control Center control. Adding widgets and controls to the Simulator's Home Screen is manual, so these were checked only by compiling and in the gallery. Both run the same `LightTheLampIntent` as the in-app path; tap them on the device in Stage 2.

## Stage 2 — device checkpoint (Ethan)

**Setup (once).**
1. Join the Apple Developer Program (check first whether SMU has a team) and sign in to Xcode.
2. Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and paste your Team ID. That one
   file signs every target and survives `xcodegen generate`. Only if `com.ethanjones.nightstand` is
   taken, also set `BUNDLE_ID_PREFIX` there; the bundle IDs and the App Group follow it.
3. Run the **"Nightstand Device"** scheme on the iPhone. It carries the Family Controls entitlement.
   Product → Archive on the same scheme uses `Device Release`, with the same entitlements.
4. On the iPhone, turn on StandBy (Settings → StandBy). Allow Live Activities when asked.

**First test: a 30-minute rehearsal (one sitting).**
1. In Debug → **Rehearsal night**, your whole window plays in 30 minutes, watched by real Screen Time.
2. Charge the phone, turn it on its side, lock it, and tap the small lamp once to fill the screen.
3. Watch the clock, "Lamp lit", the ship's light and, at the end, "… reached port".
4. Optionally, use a picked app for a few minutes to see the lamp dim when you next open Nightstand.
5. Read Debug → **StandBy & Screen Time log** (shareable).

**Then a real night.**
1. Light the lamp at bedtime. A tap on the lamp says when lighting early would outlast StandBy's 8 hours.
2. Dock the phone and tap the lamp.
3. In the morning, read the log. It records whether iOS ended the Live Activity, and whether the app
   restarted it.
4. To try the restart without waiting 8 hours, use Debug → **End the Live Activity**, or open
   `nightstand://debug/end-live-activity` (debug builds) from a Shortcut, then reopen the app.

### 🔶 Needs a real iPhone
- 🔶 **Screen Time detection.** Authorization, the app picker, and threshold events at 1/2/5/10/15/20/30/45/60 min. Step-by-step table with expected log lines: [docs/decisions/detection.md → Stage 2 checklist](docs/decisions/detection.md#needs-a-real-iphone-stage-2-checklist-detection). Read results in Debug → *StandBy & Screen Time log*.
- 🔶 **Overnight DeviceActivity schedule.** Does a single wrap-around schedule work? If not, set `ScreenTimeDetector.overnightStrategy = .splitAtMidnight` (one line).
- 🔶 **Monitor extension.** Stays under ~6 MB. Probe whether `Activity.activities` is visible from it (D-09; 0 expected).
- 🔶 **CoreMotion stillness.** Activity history populates `NightResult.stillness`.
- 🔶 **Live Activity survives a full night in StandBy.** Covers the 8 h limit plus 4 h linger, the live clock across midnight, the ship's light and the arrival reveal, and how heavy the view archive is at the town stage. The app now restarts a missing activity whenever it runs at night; the log shows what iOS did.
- 🔶 **StandBy presentation.** It shows the minimal lamp glyph first; tap for the full scene. Does the full scene persist overnight on an always-on iPhone? Is red night mode legible on the real panel?
- 🔶 **LiveActivityIntent from a locked phone, and from a bedtime Shortcuts automation.**
- 🔶 **Fallback.** If the Live Activity can't last the night: widgets ("Night Clock" in StandBy) plus in-app mode. The scene code is shared, so this is a swap, not a rewrite.

## Stage 3 — release (Ethan)

Built and ready: debug tools only in Xcode and TestFlight builds (D-25), an opt-in bedtime reminder
(D-26), optional tips (D-27), larger-text support, the UI review fixes
([ui-review.md](docs/decisions/ui-review.md)), version 1.0.0, and a Release build check in CI.
Problems found on the device in Stage 2 come first.

1. **Join the Apple Developer Program** and put the paid Team ID in `Config/Local.xcconfig`.
2. **Request Family Controls (Distribution)** for both `com.ethanjones.nightstand` and
   `com.ethanjones.nightstand.monitor` (developer.apple.com → Account → Request Capability). Do this
   first: approval can take weeks, and TestFlight builds with Screen Time wait on it.
3. **Create the app in App Store Connect.** The name check happens here; candidates are in
   [listing.md](docs/release/listing.md).
4. **Sign the Paid Apps Agreement** and set up tax and banking. Tips need it even in a free app.
5. **Create the three tips** (consumables, IDs and names in listing.md), each with a review
   screenshot of the tip sheet run from Xcode.
6. **Host the privacy policy and help page** ([privacy-policy.md](docs/release/privacy-policy.md),
   [support.md](docs/release/support.md)). Paste their URLs, a feedback email and, once assigned,
   the App Store ID into `App/Core/AppLinks.swift`; the About rows appear only when filled in.
7. **Screenshots:** `scripts/app-store-screenshots.sh` → `build/appstore/` (6.9″, the one size
   required).
8. **TestFlight.** Archive the **"Nightstand Device"** scheme (Device Release), the only one with
   Family Controls. Bump `CURRENT_PROJECT_VERSION` in `project.yml` (then `xcodegen generate`) for
   every upload. Internal testers first, then external testers for a week of real nights.
9. **Submit** with the review notes from listing.md.



CI (GitHub Actions, `.github/workflows/ci.yml`): package tests on every push to `main`; the full
build of both schemes plus app tests on pull requests, or on demand with `gh workflow run ci.yml`.

```bash
xcodegen generate                                    # only after editing project.yml
xcodebuild -scheme Nightstand -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
cd Packages/NightstandKit && swift test              # fast Core + Scenes tests on macOS
cd Packages/NightstandKit && swift run SceneRenderer # PNGs of every scene → renders/
```

`scripts/showcase.sh [out] [content-size]` captures every screen with no taps (DEBUG showcase
launches on a throwaway store; see `App/Features/Debug/Showcase.swift`), for UI review and Dynamic
Type checks.

In the Simulator, open the debug menu (bug icon on the home screen) for:
- **Fast-forward a night** (1 min = 1 h), which plays a whole night in 8 minutes;
- lamp **flickers / dims / goes dark**;
- **Jump to morning**;
- **Reset all state**;
- the **Surface gallery**, which shows every widget and Live Activity view, with a red night-mode toggle.
