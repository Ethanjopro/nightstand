# Nightstand — Build Plan & Status

Stage 1 is built entirely in the iOS Simulator. Anything marked **🔶 needs real iPhone** is written
and compiles, but can only be exercised on a device (Stage 2).

## Stage 1 — build the app

| # | Item | Status |
|---|---|---|
| 1 | Xcode project, targets (app, widgets + Live Activity, DeviceActivityMonitor), App Group, shared state | ✅ |
| 2 | Game rules and unit tests | ✅ |
| 3 | Art: night scene, morning scene, world growth stages | ⏳ |
| 4 | Live Activity with the time built in | ⏳ |
| 5 | Schedule settings and the "Light the lamp" intent | ⏳ |
| 6 | Detection protocol, simulated detector, debug menu | ⏳ |
| 7 | Morning summary, streaks, world growth | ⏳ |
| 8 | Widgets, in-app mode, onboarding | ⏳ |
| 9 | ScreenTimeDetector and CoreMotion | ⏳ 🔶 |

## Needs a real iPhone (Stage 2 checklist)

- 🔶 **ScreenTimeDetector**: FamilyControls authorization (`.individual`), the `FamilyActivityPicker` selection, and DeviceActivity schedule events at 1/5/15 min.
- 🔶 **NightMonitorExtension**: threshold callbacks write to the shared ledger. Probe whether `Activity.activities` is visible from the extension (D-09).
- 🔶 **Overnight DeviceActivity schedule**: does a single schedule from 22:30 to 06:30 work, or does it need the two-interval fallback?
- 🔶 **CoreMotion stillness** (`CMMotionActivityManager` history).
- 🔶 **StandBy**: the minimal vs. full-screen presentation overnight, and red night-mode legibility on a real display.
- 🔶 **Live Activity survives a full night**: the 8 h limit plus 4 h linger, timers still running, the live clock correct after midnight.
- 🔶 **LiveActivityIntent from a locked device / bedtime Shortcut automation.**
- 🔶 **Family Controls entitlement** in the Device configuration: requires the Apple Developer Program.

## How to run

```bash
xcodegen generate                                   # only after editing project.yml
xcodebuild -scheme Nightstand -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
cd Packages/NightstandKit && swift test             # fast rules tests on macOS
cd Packages/NightstandKit && swift run SceneRenderer # PNGs of every scene → renders/
```
