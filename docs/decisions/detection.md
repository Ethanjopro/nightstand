# Detection pass — decisions & Stage 2 checklist

Roadmap item 9 (Screen Time + CoreMotion), with the detector wiring from item 6.
Everything here compiles for the simulator, the `Device` configuration and a generic iOS device,
but **none of it can run without a real iPhone** and a paid developer account. The decisions that
can be tested without one (names, schedule planning, what the monitor records, stillness maths)
are pure functions in NightstandCore with unit tests (`swift test`: 67 tests, 26 new).

## What was built

| Piece | Where | Runs where |
|---|---|---|
| Shared naming, schedule planning, "what to record" decision | `NightstandCore/Detection/ScreenTimeProtocol.swift` | app + monitor + tests |
| Rolling night log (`monitor-log.txt`) | `NightstandCore/Detection/MonitorLog.swift` | app + monitor |
| Stillness maths (history → `StillnessReport`) | `NightstandCore/Detection/StillnessAnalysis.swift` | app + tests |
| `ScreenTimeDetector` (schedules, status, fallback) | `App/Detection/ScreenTimeDetector.swift` | app, real iPhone |
| Selection persistence | `App/Detection/ScreenTimeSelectionStore.swift` | app |
| `NightMonitorExtension` | `Monitor/NightMonitorExtension.swift` | extension, real iPhone |
| `MotionStillness` | `App/Detection/MotionStillness.swift` | app, real iPhone |
| `ScreenTimeSetupView` | `App/Detection/ScreenTimeSetupView.swift` | app |
| `MonitorLogView` (for the debug menu) | `App/Detection/MonitorLogView.swift` | app |
| `DetectorFactory.screenTimeStatus` | `App/Detection/DetectorFactory.swift` | app |

## Decisions

### DT-01 · The rules around Screen Time live in Core, as pure functions
The app (which schedules) and the monitor (which listens) have to agree exactly on activity names,
event names, how a night is split across schedules and how a reading is turned into a ledger
sample. Core is the only module both link, the extension may link nothing heavier, and none of the
real thing runs in the simulator. So the *decisions* are plain `String`/`Date` code in
`ScreenTimeProtocol.swift` and `ScreenTimeReading.decide(...)` is a pure function the extension
calls, while the framework calls (`DeviceActivityCenter`, `AuthorizationCenter`) stay in the thin
device-only shell. Result: duplicate callbacks, stale schedules, late callbacks and the midnight
carry are all unit-tested on a Mac instead of discovered at 3 am.

### DT-02 · Nine events: 1, 2, 5, 10, 15, 20, 30, 45, 60 minutes
The game's thresholds are 1 / 5 / 15 min (`GameConstants`), so those are exact. The extras give the
morning story a finer sense of "how long" at nine callbacks per interval, still cheap. A test fails if
`GameConstants` is retuned to a value the event grid doesn't contain. Events use `includesPastActivity:
false` (iOS 17.4+; target is 18) so only use after the lamp is lit counts.

### DT-03 · Overnight: one wrap-around schedule by default, a split fallback behind one constant
Research (platform-facts Q7) found no confirmation that DeviceActivity accepts a schedule whose
start is after its end. The brief for this pass asked for both, so:

- `ScreenTimeDetector.overnightStrategy` (one line, `static let`) is `.singleSchedule`: 22:30 → 06:30
  as one activity named `nightstand.<night id>.w`.
- If DeviceActivity *throws* a shape error (`invalidDateComponents`, `intervalTooShort/Long`) for the
  wrap, the detector falls back to the split on its own, and says so in the log.
- `.splitAtMidnight` runs `nightstand.<id>.a` (bedtime → 23:59:59) and `nightstand.<id>.b` (00:00 → wake). Thresholds restart
  in each interval, so for `.b` the monitor records `carry + minutes × 60`, where `carry` is the highest
  Screen Time reading stamped before midnight (debug readings are not carried). It is a lower bound,
  the highest threshold crossed before midnight, which is all Screen Time can tell us.
- A half shorter than 15 minutes (bedtime 23:50) is dropped rather than failing the whole night, as
  is a half that has already ended (lamp lit after midnight would otherwise schedule a pre-midnight
  interval that resolves to *tomorrow* evening).
- If the schedule is accepted but silently never fires, no code can detect that; the Stage 2 test C
  below is what decides.

The name carries the night's id so a callback from a finished night can never be mistaken for tonight's.
All schedules use `repeats: false`: they end by themselves at wake-up even if the app never runs again
(a repeating schedule would be a zombie that needed `stopMonitoring`, which a force-quit app never calls).
Before starting, the detector also stops any leftover `nightstand.*` activities, because DeviceActivity
allows 20 monitored activities per app and a leak would eventually block lighting the lamp.

### DT-04 · The schedule starts where the lamp starts
`intervalStart` is the watched span's start (`max(litAt, bedtime)`, floored to the minute), not always
bedtime, and the end is wake-up. Time-only components with seconds set, never mixed with a date
(mixing fails silently, Forum 729841). Lighting the lamp 23:15 for a 22:30 bedtime schedules
23:15 → 06:30. Fast-forward nights (a few minutes long) and spans under 15 minutes schedule nothing
and **do not throw**: the simulated detector covers them, so `AppModel` isn't pushed into its
"couldn't start Screen Time" notice.
Assumption to verify (test D): a schedule started *inside* its interval begins monitoring immediately.
This is the widely used "monitor from now" pattern, but isn't documented.

### DT-05 · The monitor decides, records, logs, and does nothing else
`NightMonitorExtension` imports Foundation, DeviceActivity, NightstandCore (and ActivityKit for the
probe). It links no SwiftUI and no scenes; the built appex links only Foundation, ActivityKit,
DeviceActivity and CoreFoundation. It reads the active night from the shared state and writes only if
the activity belongs to *that* night. Each reading is stamped `min(now, window.end)` so a late callback
still lands inside the window (scoring drops readings after wake-up).

Idempotent by construction: a reading that wouldn't raise the ledger's maximum is not written
(`ignored: already recorded`). Duplicate and early callbacks are documented on iOS 18.5/26 (Forum
786854, 840907). `SharedStore.record` is coordinated and posts the Darwin notification, so a running
app refreshes immediately.

### DT-06 · Every callback leaves one line in `monitor-log.txt`
The extension runs unseen in the middle of the night. A capped (120 lines) text file in the App Group,
mirrored to the unified log (Console.app, subsystem `com.ethanjones.nightstand`), records: the schedule
the app asked for and the interval the system says it will run; `interval started/ended`; every
threshold with what was recorded or why it was ignored; the D-09 probe; the motion result. This is
what makes the Stage 2 checklist answerable in the morning. `MonitorLogView` shows it in the app.

### DT-07 · D-09 probe: count only, once, after the reading is written
On the first threshold of a night the extension appends
`probe Activity<NightActivityAttributes>.activities.count = N`. It runs after the sample is safely
saved, only counts, and touches nothing. Expected 0 (research Q3). If N ≥ 1, the monitor *can* see the
Live Activity and a later pass may let it update the lamp in StandBy.

### DT-08 · The selection is a JSON file in the App Group, and "available" means "actually ready"
`FamilyActivitySelection` is `Codable`; it is saved to `screentime-selection.json` beside `state.json`,
so "Reset all state" forgets it too and no second store exists. `isAvailable` is: not the simulator,
and authorization is `.approved` right now, and the selection names something. It is checked live, not
read from a flag, because the player can revoke access in Settings at any time. `ScreenTimeStatus`
(`simulator / notAllowed / nothingChosen / ready`) exposes the same truth for Settings and the debug menu.

### DT-09 · CoreMotion is a quiet footnote, and never asks at the wrong moment
- **Permission:** the first query shows a system alert. `resolve()` runs on launch, so asking there would
  put an alert over the morning reveal. So `report(for:)` returns nil unless access is already granted;
  the question is asked once, in the Screen Time setup, right after the picker, where the reason is on
  screen ("It also notices if the phone sat still"). Declining costs nothing.
- **History:** CoreMotion records *changes*, so a phone that sat on the nightstand has nothing inside
  the window; the query reaches back 24 h to find the record that says where it came to rest.
- **Rules (tested):** low-confidence movement is noise and never changes state; a pickup is still → moving
  at medium confidence or better (the spec); unknown time is left out of the share; if less than half the
  window is explained, there is no report rather than a guess.
- **Timeout:** 3 s, using a continuation resumed exactly once by whichever comes first, the query or the
  timer. (A task group can't do this: it waits for every child and a CoreMotion query can't be cancelled.)
- It never changes the score; it only fills `NightResult.stillness`.

### DT-10 · The setup screen: one promise, one ask, always an exit
Closest award-recognised precedent: Opal (ADA 2025 Social Impact finalist, praised for easy-to-set-up
customisations); the brief (§7) puts the Screen Time priming screen last in onboarding with the line
"Nightstand counts minutes, never what you do." and a "Skip — use in-app mode" link. Choices:
- The headline is the promise, and it is *literally true*: Screen Time hands apps opaque tokens, never
  app names, so Nightstand cannot know what you did. That honesty is the whole privacy story.
- Three one-line rows (pick apps or categories; stays on the iPhone; also notices stillness), no
  paragraphs. Primary button is moonlight on black: **lamp gold stays reserved for light** (the DS rule),
  and the only gold on the screen is the little lamp.
- Every failure is a gentle sentence with a way forward: closed the picker empty ("so the lamp has
  something to listen for"), declined or Face ID cancelled (try again or in-app mode), unavailable
  (in-app mode "works just as well"). No error codes, no dead ends.
- Simulator: a short explanation that Screen Time needs a real iPhone and a practice detector keeps
  watch. `onFinished(false)`.
- The view rebuilds the detector (`updatePreferences { screenTimeConfigured = true }`) as it finishes,
  so tonight's lamp already uses Screen Time rather than waiting for a relaunch.
- Dynamic Type via `@ScaledMetric` on DS fonts; ScrollView; Reduce Motion skips the glow fade.

### DT-11 · Private helpers are prefixed (`Setup…`)
All five passes compile into one module; the view's helper types are `private` and named
`SetupLampGlow` / `SetupPromiseRow` / `SetupPrimaryButton` so a merge can't collide with another pass.

---

## Needs a real iPhone: Stage 2 checklist (detection)

**Before anything.** Paid Apple Developer Program account. In Xcode → Signing & Capabilities add
**Family Controls** to `Nightstand` and `NightstandMonitor`, and **App Groups**
(`group.com.ethanjones.nightstand`) to `Nightstand`, `NightstandMonitor` and `NightstandWidgets`.
Run the **"Nightstand Device"** scheme (it uses `Config/Nightstand-Device.entitlements` and
`Monitor-Device.entitlements`; the plain "Nightstand" scheme has no Family Controls and Screen Time
will report "unavailable"). Development builds need no distribution request.

**How to read results.** In order of effort:
1. In the app: Debug menu → *Monitor log* (`MonitorLogView`), or `DetectorFactory.screenTimeStatus()`
   for setup state. *(The shell pass is asked to link both; until then, use 2.)*
2. Console.app on a Mac with the iPhone connected: select the device, filter *subsystem:
   com.ethanjones.nightstand* (category `NightLog` has monitor + app lines, `ScreenTime` the detector).
3. Not possible: Xcode's "Download Container" does not include the App Group container.

Log line shapes: `[app] scheduled w 22:30-06:30, 9 events, system's next interval: …`,
`[monitor] interval started 8F2C.w`, `[monitor] usage.5 8F2C.w recorded 300s`,
`[monitor] usage.5 8F2C.w ignored: already recorded`, `[monitor] probe …count = 0`,
`[app] stillness: 3 records -> 100% still, 0 pickups`, `[app] stopped 3 possible schedules for 8F2C`.
(`8F2C` is the first four characters of the night's id; the suffix is the segment: `w` whole, `a`, `b`.)
Data of record: `ledger-<night id>.json` and `state.json` in the App Group; the in-app lamp, the Live
Activity and the morning summary all read from the ledger.

**Quick daytime rig (no waiting for night).** Settings → bedtime = 20 minutes from now, wake = bedtime + 4 h
(the minimum window). The lamp may be lit up to 4 h before bedtime. Light it, wait for bedtime, then
use one of the *picked* apps with the screen unlocked, then lock the phone and wait ~1 minute.

| # | Tap / do | Expect | Where to see it |
|---|---|---|---|
| A | Onboarding (or Settings) → Screen Time step → **Continue** | System sheet "Allow Nightstand to access Screen Time?" → Continue → Face ID/passcode → the picker with header "Which apps pull you out of the night?" → pick Safari + one category → **Done** → Motion & Fitness prompt → Allow → step ends. Settings → Screen Time → Apps With Screen Time Access lists Nightstand | System UI; `screenTimeStatus()` = `ready`; `screentime-selection.json` exists |
| A2 | Repeat A and **cancel** Face ID | Gentle "That's all right…" line, buttons "Try again" / "Skip — use in-app mode"; nothing saved | UI |
| A3 | Close the picker with nothing picked | "Pick at least one app or category…" | UI |
| B | Light the lamp (quick rig) | `[app] scheduled w HH:MM-HH:MM, 9 events, system's next interval: <a start/end pair that contains now or bedtime>`; if lit after bedtime, `[monitor] interval started xxxx.w` appears at once (D) | Monitor log |
| B1 | In a picked app for 1 min, then lock | `[monitor] usage.1 xxxx.w recorded 60s` within ~a minute; **open Nightstand: lamp flickers**; ledger sample `cumulative: 60, source: screenTime` | Log, ledger file, Night view |
| B2 | Continue to 5 min total (one session is fine) | `usage.2 … 120s`, `usage.5 … 300s`; lamp **dims**, ship's arrival slides past wake-up | Log, Night view, Live Activity after foreground |
| B3 | Continue to 15 min total | `usage.10`, `usage.15 … 900s`; lamp **dark** for 45 min then dim | same |
| B4 | Probe | After the first `recorded 60s`: `probe … count = N`. **0 expected** (D-09 stands). If N ≥ 1, note it: the monitor can see the Live Activity | Monitor log |
| C | Real overnight: bedtime 22:30, wake 06:30, light at ~22:00, put the phone on the charger, use a picked app for ~2 min at ~23:00, sleep | Morning log has `scheduled w 22:30-06:30 … next interval: 22:30 to 06:30`; `interval started xxxx.w` at ~22:30; `usage.1`, `usage.2` near 23:00; `interval ended xxxx.w` at ~06:30; the morning summary shows ~2 min of use. **If `interval started` never appears at 22:30, or the line `single overnight schedule refused` appears, the wrap does not work: set `overnightStrategy = .splitAtMidnight`** (one line, `ScreenTimeDetector.swift`) | Log, morning summary |
| C2 | With `.splitAtMidnight`: use a picked app 5 min before midnight and 5 min after | `scheduled a …`, `scheduled b …`; `usage.5 xxxx.a recorded 300s`; after midnight `usage.5 xxxx.b recorded 600s` (300 carried + 300). Ledger keeps `max` = 600 | Log, ledger |
| D | Light the lamp *late* (23:15 for a 22:30 bedtime) | `interval started` immediately at lighting. If it only starts the next evening, a schedule begun inside its interval does **not** start now: change the start in `ScreenTimePlan.segments` to the next whole minute from now | Monitor log |
| E | Look for `ignored: already recorded` in the logs | Appears now and then (duplicate/early callbacks). Not an error. `ignored: belongs to another night` / `no lamp is lit` means a stale schedule fired after resolve; harmless | Monitor log |
| F | Debug menu fast-forward night on the device | `[app] not scheduled: fast-forward night`; simulated triggers still work and write to the same ledger | Log |
| G | Settings → Screen Time → Apps With Screen Time Access → remove Nightstand, relaunch | `screenTimeStatus()` = `notAllowed`; lighting the lamp still works on the simulated detector | UI |
| H | Memory: before a threshold, Xcode → Debug → Attach to Process → *NightstandMonitor* | Stays under ~6 MB (no SwiftUI/scenes linked); the callbacks keep arriving through the night | Xcode gauges; log continuity |
| I | CoreMotion: allow motion in A; leave the phone untouched all night; pick it up once at ~03:00 on another night | `[app] stillness: N records -> 100% still, 0 pickups`; then `… 99% still, 1 pickups`. `NightResult.stillness` in `state.json` (`recentNights[0]`). Denied access: no stillness line and no alert in the morning | Log, state.json |

Known unknowns these decide: (1) wrap-around schedule; (2) immediate start when begun inside the
interval; (3) the monitor's view of Live Activities; (4) real callback timing/lag when the phone is locked
and idle; (5) whether a force-quit app still gets threshold callbacks written to the ledger (it should —
that is why the monitor, not the app, writes).

---

## Review pass

### DT-12 · The first half is measured to the second DeviceActivity sees, and each half starts on its own
Two faults in the split fallback (DT-03), both found in review:

- **The 15-minute minimum counted the wrong end.** The pre-midnight half is handed `23:59:59` as its end, so a
  bedtime of 23:45 leaves 14:59 (below DeviceActivity's minimum, `intervalTooShort`) although the span to midnight
  is exactly fifteen minutes. `ScreenTimeSegmentPlan.intervalLength` is the length DeviceActivity will really see
  (one second short of `end` for `.beforeMidnight`), and the plan is filtered on that. `end` stays midnight, so the
  halves still meet and the monitor's carry arithmetic is untouched. Tests pin 23:45 (only `.b`) against 23:44 (both).
- **One refused half no longer drops the other.** `begin` used to `try` each segment in turn, so a rejection of `.a`
  threw before `.b` was tried and the lamp watched nothing. `ScreenTimePlan.startEach` (Core, so a test can drive
  it with a throwing closure) tries every segment and returns a report of what started and what failed. The
  detector logs each refusal, logs "watching b only; the rest of the night is not covered" for a partial start,
  and throws only if **nothing** started, so `AppModel.lightLamp` still falls back to the in-app detector with a
  notice in that case and only that case. The wrap-around fallback (DT-03) runs under the same rule: it is taken
  when the single schedule was refused with a shape error and nothing else is watching.

### DT-13 · Settings asks the system, and its setup sheet only promises what it does
Two faults in how Settings showed and opened Screen Time (DT-08, DT-10):

- **The status row read a preference.** `preferences.screenTimeConfigured` is set once and never cleared, so access revoked in
  the system Settings app (Stage 2 test G) still read "On, watching the apps you chose" while the lamp ran on the
  simulated detector. The row is now driven by `DetectorFactory.screenTimeStatus()`, the same answer the detector
  factory uses, with a line for each state: ready ("On, watching the apps you chose"), allowed but nothing picked,
  not allowed (a revoked grant says "access was turned off in the Settings app"), and the Simulator. A ready Screen Time with
  the Advanced detector set to Simulated says so, because nothing else on screen would explain why the lamp ignores real use.
  The status is cached in `@State` (it builds a detector and reads the selection file) and asked again on appearing, on
  returning to the app, and when the setup sheet closes.
- **A secondary button promised a switch it did not make.** The setup sheet's "Skip — use in-app mode" calls
  `onFinished(false)`, which in onboarding means in-app mode, but from Settings changes nothing, so it promised too much.
  `ScreenTimeSetupView` takes a `context` (`.onboarding` by default, so onboarding is unchanged; `.settings` from Settings).
  In Settings the way out reads "Keep current setting", the declined and unavailable lines say "leave things as they are" and
  "Nothing has changed", and when Screen Time can't run the primary button is the only exit (no duplicate). `onFinished(false)`
  there leaves the preference, the selection and the detector exactly as they were.

### DT-14 · "Nightstand Device" archives with Family Controls, in a release-style configuration
The scheme's Run and Test used the debug-style `Device` configuration (Family Controls entitlements, `DEVICE_BUILD`), but
its Archive pointed at plain `Release`, which carries only the App Group. An archive made from "Nightstand Device"
therefore shipped without Family Controls: Screen Time would report `notAllowed` for good and nothing in the build would
say why. `project.yml` now has a fourth configuration, **`Device Release`** (release-style, optimised, no `DEBUG`), with
`Config/Nightstand-Device.entitlements` on the app, `Config/Monitor-Device.entitlements` on the monitor and the
`DEVICE_BUILD` condition, and the scheme's Archive and Profile actions use it. Run and Test keep `Device`. Checked with
`-showBuildSettings` for each target and configuration (the partial name match XcodeGen does for `configs:` keys, where
`Release` and `Device` both occur in `Device Release`, resolves to the full-name entry), and both schemes build; the
Device Release configuration compiles too. An actual archive needs a team, so it stays on the Stage 2 list (PLAN.md).
