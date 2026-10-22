# System surfaces: decisions

Live Activity, the "Light the lamp" intent, Shortcuts, the Control, and the widgets. Written by the
surfaces pass. Each entry says what was decided and why; research references point to
`docs/research/design-brief.md` (the brief) and `docs/research/platform-facts.md` (platform facts).

The art itself (the night scene, the morning scene, the diorama, the lamp glyph) belongs to the art
pass. These surfaces are the frame around it and the logic that chooses what to show.

---

## Item 4: Live Activity

### S-01 · "Lamp lit 3h 12m" is live system text (`LampLitText`)
Checked at compile level against the iOS 26.2 SDK, and the output formats checked on macOS.

| Candidate | Result |
|---|---|
| `Text(.durationOffset(to: litAt), format: Duration.UnitsFormatStyle(...))` | Compiles (`Duration.UnitsFormatStyle` is a `DiscreteFormatStyle`). **Wrong sign:** `durationOffset(to:)` counts *toward* a date, so a past `litAt` is negative and prints `-3h 12m`. A `TimeDataSource` can't be negated or take an absolute value. |
| `Text(.dateRange(startingAt: litAt), format: Date.ComponentsFormatStyle(style: .narrow, fields: [.hour, .minute]))` | Compiles. The range is `litAt` up to now, so it is positive and prints `3h 12m`, `2m` in the first hour, `0m` at the start. |

`LampLitText` (Shared/Surfaces/LampLitText.swift) uses the second. Both styles are Foundation types, so
the D-02 trap (the system renderer can't decode *app-defined* format styles) doesn't apply. It only
changes once a minute, which is gentler than a seconds counter (and the research notes that seconds are dashed
under always-on). **Not yet confirmed on the simulator that it ticks**; the coordinator verifies.
`SceneCaptionText` (art) can adopt it: it is a one-line view with no dependencies beyond SwiftUI.

### S-02 · The Lock Screen frame: 160 pt, 14 pt margins, a rounded painting on black
- Total height is a fixed 160 pt (taller is truncated; platform-facts Q5, and the over-tall card was clipped when tested).
- 14 pt margin on all sides (brief §4, HIG). The scene is clipped to a continuous rounded rectangle so its edge is
  a chosen border; the brief warns that art running to an activity's edge is cut off when StandBy scales it 2x.
- Background is pure black (`.activityBackgroundTint(.black)`), which StandBy extends to the whole screen, so the
  black around the painting becomes the phone's bezel.
- `isActivityFullscreen` (StandBy) only changes the corner radius, 11 vs 12 pt, to stay concentric inside the card
  (outer radius minus margin). The 2x scale handles everything else. The radii are estimates to confirm on a device.
- `showsWidgetContainerBackground` is a widget key, not an activity one. The widgets (S-14) read it, the activity doesn't.

### S-03 · A flicker is drawn steady in still surfaces
`LampLevel.resting` maps `.flicker` to `.steady`. A flicker lasts ten minutes (`GameConstants.flickerSpell`), but
the Live Activity has no way to hear that it ended (the app is asleep), so a frozen "flicker" would report the
wrong lamp all night. The story the morning tells is "the lamp flickered, then steadied".
Widgets don't need this: each timeline entry computes `ledger.level(at: entry.date)`, which already expires spells.

### S-04 · A dark lamp relights by timer, not by update
`ContentState.darkUntil` says when the keeper relights a dark lamp. Nothing runs to update the activity at that
moment, so while the lamp is dark the view draws two scenes: the dim scene underneath and the dark one on top with
`.disappears(at: darkUntil)` (D-02's timer erase). Only in this rare state is the scene drawn twice.
To confirm on the simulator: dark lamp, wait for `darkUntil`, the dim lamp should appear with no update.

### S-05 · Dynamic Island
- **Compact:** the lamp glyph (gold, 22 pt) on the left, the live clock on the right. No AM/PM, so it fits.
- **Minimal (and StandBy's first view, D-16):** the lamp inside a thin ring that fills as the ship nears port. The
  ring is the system's own `ProgressView(timerInterval:)` with the built-in circular style, so it moves with no
  updates. Flighty's lesson (brief §4): one simple circular progress element, readable without live updates. If
  the ring doesn't draw in StandBy the glyph alone still stands; to confirm on the simulator/device.
- **Expanded:** leading = lamp and ship name, trailing = clock, bottom = a thumbnail of the painting (clock and caption hidden)
  beside "Lamp lit 3h 12m" and "In port by 6:30 AM". If the lamp dims, the arrival time moves later, which the
  morning will also say.
- The expanded thumbnail uses `.still` rendering so the ship stays correct whenever the Island is opened. It costs a few
  timer views; only drawn while the Island is expanded.
- Colour: gold for the lamp, warm off-white for text. All elements read in luminance (brief §2a: StandBy night mode
  replaces hue).
- `NightActivityMinimalView(state:)` keeps its original initializer; `init(attributes:state:)` adds the ring.

### S-06 · The night is silent
No `alertConfiguration` anywhere. Alerts light the screen; the brief's Do/Don't says never.

### S-07 · Lifetime
- The controller throws `LiveActivityError.disabled` when Live Activities are off, before `Activity.request`, so
  `AppModel` shows its existing notice. The lamp is still lit; the night still counts.
- Ending: when the night ends near wake-up (within `wakeGrace`, 30 min) the arrived scene stays up for 20 minutes; when the
  player puts the lamp out early, or after a reset, it is dismissed at once. Lingering a night scene after the
  player chose to stop would be clutter.
- `AppModel.endOrphanedActivities()` ends activities from any other night. Call it on launch.
- Not restoring after the 8 h cap: the app is asleep overnight and could not restart it. The ended activity stays up to
  4 h more with timers running (platform-facts Q4), and everything in it is date-driven (D-02).
- `ClosedRange(litAt...voyageEnd)` traps if `voyageEnd < litAt`, which a final update can produce. The range is clamped.
