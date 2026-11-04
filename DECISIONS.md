# Nightstand — Design Decisions

Decisions made while building Stage 1, with the reason for each. Research behind them lives in
[`docs/research/`](docs/research) (design brief from award-winning apps; platform fact-check).

---

## Platform & architecture

### D-01 · Deployment target is iOS 18.0
The spec allows "iOS 17 or later". iOS 18 adds `Text(.currentDate, format:)` (`TimeDataSource`), the
only way to show a **live wall-clock** in a Live Activity without the app running. Verified on the
iOS 26.3 simulator Lock Screen: it ticks minute-by-minute with no updates. iOS 17 has no equivalent
(`Text(startOfDay, style: .timer)` breaks at midnight and can't do 12-hour time). iOS 18 runs on
exactly the same iPhones as iOS 17 (XS/XR and later), so nothing is lost.

### D-02 · The night scene is a "living painting" driven only by dates
The app isn't running overnight and there's no push server, so everything that moves in the Live
Activity is driven by system-rendered timer views. A simulator spike (Lock Screen, iOS 26.3) found:

| Technique | Result |
|---|---|
| `Text(.currentDate, format: .dateTime.hour().minute())` | ✅ live clock |
| `ProgressView(timerInterval:)` used as a **mask** | ✅ keeps animating |
| …masked 3× (now 5×, see D-24) | ✅ the ~25%-opaque track "ghost" drops to ~1.5% (5×: ~0.1%) |
| reveal mask + lagged `destinationOut` cover in a `compositingGroup` | ✅ a single object glides across with **zero updates** |
| custom `DiscreteFormatStyle` / custom `ProgressViewStyle` | ❌ renderer can't decode app types, blanks the view |
| `staleDate` → `isStale` re-render | ❌ didn't re-render on its own; never rely on it |

These became reusable primitives in `NightstandScenes/LivingPainting.swift`: `timerReveal`,
`appears(at:)`, `disappears(at:)`, `TimerGlide` (the ship's running light crossing the water) and
`TimerSteps` (discrete positions). Nights longer than the ~8 h Live Activity limit stay correct
because every element is date-driven: when iOS ends the activity it lingers up to 4 h on the Lock
Screen with timers still running, and the ship's arrival at wake-up is itself a timed reveal.

### D-03 · XcodeGen with synced folders; the generated project is committed
`project.yml` is the source of truth; `Nightstand.xcodeproj` is generated and committed so the project
opens without tools. Targets use Xcode 16 **synchronized folders**, so adding a Swift file never edits
the `.pbxproj`. Regenerate after editing `project.yml`: `xcodegen generate`.

### D-04 · Code lives in a local package, split by who may link it
- **NightstandCore** — rules, models, constants, App Group store, story tables, Live Activity
  attributes. No UI. Linked by the app, the widget extension **and** the DeviceActivityMonitor
  extension (which has a ~6 MB memory ceiling, so it must never link the art).
- **NightstandScenes** — all art, drawn in SwiftUI. App + widgets only.
- **SceneRenderer** — a macOS command-line tool (`swift run SceneRenderer`) that renders every scene
  to PNG, so the art can be reviewed without a simulator.
Core tests run in seconds with `swift test`, and through the app scheme with `xcodebuild test`.

### D-05 · Shared state: App Group JSON + per-night usage ledgers (SwiftData for the log)
`state.json` holds the `GameState` (schedule, progress, active night, unseen morning). Usage readings go
to separate `ledger-<night>.json` files so the monitor extension only ever appends to its own file
and never races the app's writes. Both are guarded by `NSFileCoordinator`; a Darwin notification tells
other processes to reload. The full keeper's log uses SwiftData (app only) because it is append-only,
browsable history; game rules never depend on it.

### D-06 · Injectable clock; pure engine
`NightEngine` takes a `GameClock` and a `Calendar`, and every rule is a pure function of explicit
dates. Tests use `FixedClock` in a fixed time zone. This is what makes fast-forward, "jump to morning"
and deterministic tests possible.

### D-07 · Intents compiled into app + widget; the app does the work
`LightTheLampIntent` is a `LiveActivityIntent`: iOS runs it **in the app's process** (launching it in
the background if needed), which is what allows `Activity.request` from a widget button, Shortcuts or
Siri. The source lives in `Shared/`, compiled into both targets (the widget needs the type for
`Button(intent:)`). The app registers itself as the `LampService` in `App.init`. Putting intents in the
Swift package was rejected: Apple's support for App Intents in static packages is inconsistent across
sources (see platform-facts Q10).

### D-08 · Screen Time is isolated behind a build configuration
FamilyControls needs a paid developer account. The `Debug`/`Release` configurations carry only the
App Group entitlement, so the simulator builds with no special capability. The **`Device`**
configuration (scheme "Nightstand Device") adds `com.apple.developer.family-controls` to the app and
the monitor extension. The monitor extension is its own target, links only Core, and is inert in the
simulator; the app picks `SimulatedDetector` whenever Screen Time isn't authorized and configured.

### D-09 · The monitor extension writes; the app catches up
Research (platform-facts Q3) found no supported way for a DeviceActivityMonitor extension to update a
Live Activity (`Activity.activities` is empty outside the app process). So the extension only writes
usage readings to the shared ledger; the lamp state in StandBy catches up the next time the app runs,
and the morning summary always reflects every penalty. Stage 2 includes a probe to confirm.

### D-10 · Swift 5 language mode, Swift Testing
Swift 6 strict concurrency adds a lot of friction around ActivityKit/WidgetKit callbacks for no user
benefit here; the package and targets use Swift 5 mode. Tests use Swift Testing (`@Test`, `#expect`),
including a property-style test that random sequences of nights never remove progress.

---

## Game rules

### D-11 · Four outcomes, none of them "sunk"
| Outcome | When | Ship | Row |
|---|---|---|---|
| **Clear night** | no use, full window | docks at dawn | +1 |
| **Brief glance** | ≥ 1 min use (lamp flickers) | docks at dawn | +1 |
| **Late arrival** | ≥ 5 min (lamp dims), or lit late / ended early | docks late, still safe | +1 |
| **Waited offshore** | ≥ 15 min (lamp dark for a while), or < 75% of the window covered | anchors offshore, docks with the next good night | resets |

The outcome is the worse of the usage tier and the coverage tier. All thresholds live in
`GameConstants.swift`. A ship that waits offshore isn't lost: it comes in with the next good night
("The Marigold and two more reached port").

### D-12 · Reward the schedule, not the longest time
Only the player's bedtime-to-wake window counts. Lighting early adds nothing, use after wake-up is
ignored, and leaving the phone on the charger all day doesn't help. Graces: lighting up to 45 min
after bedtime and ending up to 30 min before wake still count as a full window.

### D-13 · "Nights in a row" counts nights the ship made port
A dim night still counts (the ship arrived, just late). The row resets only after a dark night or a
skipped night. **World growth is driven by total ships docked, never by the row**, so a reset never
undoes anything. This follows Gentler Streak's (Apple Design Award 2024, Social Impact) lesson that a
modest night is still a good night, and its habit of comparing you to your own history. The best run
is always shown next to the current one, and a reset reads "A new run begins."

### D-14 · One new thing every good morning
Each docked ship adds one piece to the world, 24 in all: ships at anchor (1–3), a harbor (4–9), a
village (10–15) and a town (16–24). The research brief suggested a slower cadence (a piece every
3 nights). We chose one per ship because "see what the light accomplished" every morning *is* the core
loop; a visible payoff after every good night keeps the habit rewarding. There are no locked slots or
countdowns. The catalog can be extended without changing any rule.

### D-15 · Fast-forward nights chain like real nights
Debug fast-forward compresses the player's window so that one real minute equals one hour, starting
now. Successive fast-forward nights take consecutive night keys, so streaks can be tested in minutes.
A real night afterwards picks the row up from there.

---

## Experience & design

Detailed records from each build pass, each decision with its reason:

| Record | Covers |
|---|---|
| [docs/decisions/art.md](docs/decisions/art.md) (A-01…A-13) | One world map in many framings; a night palette authored by luminance for red mode (measured contrast); hand-drawn feel from seeded geometry; lamp levels as shapes; world-growth zones; morning choreography; glyph; app icon |
| [docs/decisions/surfaces.md](docs/decisions/surfaces.md) (S-01…S-17) | Live Activity frame (160 pt, 14 pt margins); live "Lamp lit"; Dynamic Island and StandBy minimal; one intent with four ways in (app, widget, Shortcuts, Control Center); widgets that pick content by moment; "Night Clock" StandBy widget |
| [docs/decisions/detection.md](docs/decisions/detection.md) (DT-01…DT-11) | Nine usage events; overnight schedule plus split fallback; an idempotent monitor that only writes; CoreMotion as a quiet footnote; the Stage 2 checklist |
| [docs/decisions/experience.md](docs/decisions/experience.md) (X-01…X-25) | Hold-to-light ceremony; a silent in-app night; synthesized sound (D major) and haptics; the morning ceremony and card; a world view with no locks |
| [docs/decisions/shell.md](docs/decisions/shell.md) (SH-01…SH-21) | Schedule dial; scoring explainer generated from constants; SwiftData keeper's log; debug menu and surface gallery; four-screen onboarding |

### D-16 · StandBy shows the minimal presentation first
The HIG and research say StandBy first shows a Live Activity's **minimal** view and fills the screen
(the Lock Screen view at 2×) only after a tap. Both are designed: a lamp glyph that reads in a 28 pt
circle, and the full scene. Whether the full scene persists overnight is a Stage 2 device check.

### D-17 · Placeholder identifiers
Bundle IDs use `com.ethanjones.nightstand*` and the App Group is `group.com.ethanjones.nightstand`.
Change both in `project.yml` and `SharedStore.appGroupID` if the developer team needs different ones.

### D-18 · Bedside-clock time format
`Date.FormatStyle.hour(.defaultDigits(amPM: .omitted))` pads US English to "01:42". The clock uses a
locale-aware `Date.VerbatimFormatStyle` instead, giving "1:42" in 12-hour locales and "13:42" in
24-hour ones, with no AM/PM. It is a Foundation type, so the widget renderer decodes it. Verified
ticking in the Live Activity on the Simulator.

### D-19 · "Lamp lit 3h 12m" is live text
`Text(.dateRange(startingAt: litAt), format: Date.ComponentsFormatStyle(style: .narrow, fields: [.hour, .minute]))`
changes once a minute with no updates. It is used in the scene caption and the surfaces. A seconds
timer was rejected: it would tick all night and shows dashes on the Always-On display. Verified on
the Simulator Lock Screen.

### D-20 · Fast-forward nights compress delays too
A dim or dark fast-forward night slides the ship's arrival by `delay / 60`, not by real hours, so the
debug loop shows a late ship in about 75 seconds instead of 75 minutes.

### D-21 · How Stage 1 was built
Research came first: two agents, one compiling lessons from award-winning apps and one fact-checking
the platform. A Simulator spike then settled the Live Activity's limits, and I wrote the core rules,
tests and API contracts. Five build passes followed in parallel, each in its own git worktree and
owning its own folders:
- art and experience on Opus, where the work was design-heavy;
- surfaces, detection and shell on Sonnet, where it was well specified.

The passes were merged with no conflicts and built after each merge. I then verified the result end
to end in the Simulator. Finally, two Opus code reviewers and a Fable design critic reviewed it.

### D-22 · What the review pass changed
Two Opus code reviewers and a Fable design critic reviewed the merged app. Every finding was checked
against the code before it was fixed. Records: A-14…A-19, X-28…X-34, S-18…S-21 and DT-12…DT-14.

**Correctness**
- `refresh()` runs one pass at a time, and resolving a night is idempotent per night. A losing
  concurrent call used to end *tonight's* Live Activity and delete tonight's ledger.
- Live Activities end per night.
- The detector is chosen again at every lighting.
- A real night can't be counted twice after debug fast-forward nights.
- Grace periods compress on fast-forward nights.
- Night keys use calendar days, so they stay distinct across daylight-saving changes.
- Lighting from an intent or deep link is refused before onboarding.
- The Screen Time split schedule respects the 15-minute minimum and starts each half independently.

**Widgets**
- They reload through an active night.
- After wake-up, before the app has run, they settle the night with the app's own engine, so the
  streak and outcome they show match the morning.

**Feel**
- The morning zooms in on the payoff (fitted to the outcome so no ship is cropped), then settles
  as the card rises.
- The card drops the repeated log text and shows "best" only when it beats the current run.
- The in-app night sits under a dark veil, and stars stay small.
- The town's lights stay dimmer than the lamp.
- The home screen frames the world in portrait.
- The ignition beam leaves the painted lantern.
- After the ship arrives, the Lock Screen says "The Marigold reached port", driven only by timers.

### D-23 · Low-risk hardening after Stage 1
Seven additions that protect or check what exists, without changing how the game plays:
- **Saves survive change.** Tolerant decoders mean missing, unknown or bad fields fall back to
  defaults. Damaged progress throws instead, and `SharedStore` backs up an unreadable `state.json`
  before any write. 9 SaveFormat tests all failed against the old decoding.
- **The art's safeguards are tests.** These cover the red-mode contrast pairs, a complexity budget
  for the Live Activity archive, and render smoke tests for every stage, lamp level, outcome and sky.
- **App lifecycle tests.** Hosted tests with injected fakes cover the race and detector bugs from
  the review. Restoring the pre-fix `resolve()` makes 4 of them fail.
- **Quiet motion.** The in-app night drops to 2–6 fps under its veil and in Low Power Mode. In the
  Simulator that's about a third of the CPU.
- **VoiceOver.** The Live Activity says "due in port by …", which stays true after arrival.
- **Privacy manifests.** Every bundle has one: no tracking, nothing collected.
- **CLAUDE.md and CI.** CI runs package tests on every push, and the full build plus app tests on
  pull requests and on demand. That keeps macOS minutes low on a private repo.

### D-24 · StandBy readiness before the first iPhone
StandBy is the main feature, so before the first device test:
- **The lamp comes back.** When the app runs during a lit night and tonight's Live Activity isn't up,
  it starts a new one with a fresh 8 hours. That covers iOS ending it at its cap, a swipe-away, or a
  failed start. `relevanceScore` is 100, so StandBy prefers it over other activities.
- **8 hours is explained, not enforced.** `NightEngine.standByCutoff` drives one calm line on Home
  when lighting now would outlast StandBy, and a faint notice after an early lighting. The lighting
  rules are unchanged.
- **StandBy is explained.** It shows a small lamp first, and one tap fills the screen. This now
  appears in onboarding and in a new Settings section, with live Live Activities status, how to turn
  StandBy on, and the Night Clock widget as a fallback.
- **The first nights leave a record.** The app writes lighting, start and restart, activity states,
  and resolutions to the shared log, next to the Screen Time monitor's lines.
- **A 30-minute rehearsal night.** It is a practice night with its own scale (8 h → ×16). Screen Time
  can schedule it because it passes DeviceActivity's 15-minute minimum.
- **Signing lives in one file.** `Config/Signing.xcconfig` plus a git-ignored `Local.xcconfig` hold
  the Team ID and bundle-ID prefix. The App Group follows the prefix everywhere.
- **Reveals use 5 mask passes, not 3.** On the Simulator Lock Screen, the 3-pass ghost of the timed
  "… reached port" caption was faintly visible hours early. Five passes remove it at the cost of two
  more timer views per reveal.

### D-25 · Debug tools exist in Xcode and TestFlight builds only
- **One switch.** `BuildChannel` (`App/Core/BuildChannel.swift`) reads StoreKit's `AppTransaction`
  environment: `.xcode`, `.sandbox` (TestFlight, and App Review) or `.production`. `AppModel.allowsDebugTools`
  is false only for the App Store. DEBUG and Simulator builds are always `.xcode`.
- **What it hides.** Settings → Advanced (the "Show debug menu" toggle and the Simulated detector),
  the Home and night debug buttons, and hold-to-fast-forward. In an App Store build the detector
  always runs as Automatic, so a Simulated choice made in TestFlight can't follow the player.
- **Unknown means hidden.** If `AppTransaction` can't be read or doesn't verify (offline on a first
  launch), the last known channel is used, and with none the tools stay hidden. A TestFlight tester
  offline on first launch loses the debug menu until a later launch. That's the price of never
  showing it to App Store players; don't loosen it.
- **App Review should see the tools.** Review builds are expected to run in the sandbox environment
  (as TestFlight does), so reviewers can fast-forward a night; the review notes say how. Confirm on
  the first submission, and if they can't, point the notes at a real night instead.
- **No UserDefaults.** The last known channel is a one-word file in Application Support, so the app
  still uses no required-reason APIs (PrivacyInfo.xcprivacy).

### D-26 · An opt-in bedtime reminder
- **Off until asked for.** A toggle in Settings (under "Your night") and a row on onboarding's schedule
  page. Turning it on asks iOS for notifications there and then; a refusal leaves it off, with a
  link to iOS Settings.
- **When.** One note an evening: 15 minutes before bedtime, or later when lighting then would
  outlast StandBy's 8 hours before wake-up, but never after bedtime (`ReminderPlan`, Core). On the
  night the clocks go back, an 8-hour window lasts 9 real hours, so that reminder comes at bedtime.
- **Never nagging.** Copy: "The lamp is ready" / "Light it when you head to bed." Tonight's note is
  dropped once the lamp is lit (any path, including the widget and Shortcuts) or the night was
  kept. The next 7 evenings are re-planned whenever the app runs, so if the app isn't opened for a
  week the reminders simply stop.
- **Tested** in Core (times, DST, long windows, small-hours bedtimes) and with a fake scheduler in
  `AppTests`. The permission prompt itself needs a device: Simulator touches inside sheets dismiss
  them in this setup.

### D-27 · Free, with an optional tip jar
- **Nothing for sale.** Three consumable tips (`<bundle id>.tip.small/.medium/.large`: "A cup of tea",
  "A can of lamp oil", "A fresh coat of paint") that unlock nothing. Every player gets the same game,
  which keeps tips inside App Review guideline 3.1.1 and keeps the app's promise of no pressure.
- **Where.** Settings → "Support the keeper": one line of why, three prices from the App Store, and
  a thank-you after. Every transaction is finished, in the sheet or by a listener started at launch.
- **Testing.** `Config/Tips.storekit` is attached to the Nightstand scheme's run action, so running
  from Xcode sells local tips. Hosted tests check the product IDs against that file; `SKTestSession`
  never took over from the sandbox inside hosted tests here (storekitd logs "Initialized with
  server Sandbox"), and XcodeGen can't attach the file to the test action, so the purchase itself
  is checked from Xcode and in TestFlight's sandbox.
