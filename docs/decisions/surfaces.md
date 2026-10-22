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
- `showsWidgetContainerBackground` is a widget key, not an activity one, and neither surface reads it. The widgets draw
  their painting as the view's own content rather than as `containerBackground`, so it looks the same whether or not
  the system keeps a container background (StandBy's night mode removes it); see S-12.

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
- Ending: with a final scene (the ship's arrival) the activity is dismissed `.after(now + 20 min)`, so the arrived scene
  lingers briefly; with none (a reset) it is dismissed at once. A refinement was tried and dropped: skipping the
  linger when the player ends the night early. Debug "jump to morning" mid-night would then dismiss instantly, which
  looks like a bug, and the final content doesn't say which kind of end it was.
- `AppModel.endOrphanedActivities()` ends activities from any other night. Call it on launch.
- Not restoring after the 8 h cap: the app is asleep overnight and could not restart it. The ended activity stays up to
  4 h more with timers running (platform-facts Q4), and everything in it is date-driven (D-02).
- `ClosedRange(litAt...voyageEnd)` traps if `voyageEnd < litAt`, which a final update can produce. The range is clamped.

---

## Item 5: "Light the lamp" intent, Shortcuts, Control

### S-08 · One intent, four doors
`LightTheLampIntent` is the single path to lighting the lamp from outside the app: the in-app button, the
widget button, the Control, and Shortcuts/Siri all call it, so there is one set of rules and one thing to test.
It is a `LiveActivityIntent`, so iOS runs it in the app's process (D-07); the widget extension compiles it only to
name it. Putting the Control on a second, widget-process intent was rejected: it could not start the Live Activity.

Its replies are one short, warm sentence, picked by outcome (the brief's tone: "Goodnight. I'll keep watch."):

| Outcome | Reply |
|---|---|
| lit | "Goodnight. The Marigold will reach port by 6:30 AM." |
| already lit | "The lamp is already burning for the Marigold." |
| too early | "It's a little early. The lamp can be lit from 6:30 PM." |
| already kept | "The lamp rests until dusk." |
| the service call throws | "The lamp wouldn't light just now. Open Nightstand to try again." |

Errors are answered in words, not rethrown: a thrown error becomes a Shortcuts failure banner, which is a harsh
last thing to see before sleep. Nothing at night asks the player to do anything (spec: no nighttime tasks).
The arrival time is the one number worth saying out loud: it tells you when the ship is due and that the
night has an end.

### S-09 · Shortcuts phrases
Four phrases, each with the app name token: "Light the lamp in Nightstand", "Light the Nightstand lamp",
"Goodnight Nightstand", "Start my night in Nightstand". The mix covers a command, a possessive form, a
sign-off that people actually say at bedtime, and the spec's own wording. Short title "Light the Lamp", the
beacon symbol, and the yellow tile, the nearest of the system's fixed tile colours to lamp gold.
A "Good night, Nightstand" form with a comma was dropped: phrases are matched as spoken words, so punctuation
adds nothing and risks a rejected phrase. The phrases are confirmed in the app's `Metadata.appintents` after the build.
Whether Siri accepts each phrase at runtime can only be checked on the simulator/device.

### S-10 · A button, not a toggle, in Control Center
A toggle showing lit/unlit would invite switching the lamp *off*, and ending a night early is a deliberate act that
belongs in the app (it costs the night). A plain `ControlWidgetButton` is the fastest honest bedtime path: Control
Center, the Lock Screen's bottom corners, or the Action button.

---

## Item 8: Widgets

### S-11 · One question decides the widget: what moment is it?
`LighthouseEntry.moment` works out, for any date, which of five moments the player is in, from the shared
state and the clock (it is never stored, so a timeline can ask about the future):

| Moment | When | The widget shows |
|---|---|---|
| welcome | onboarding unfinished | the empty world, "Set up your lamp" |
| ready | the lamp can be lit (from 4 h before bedtime until wake-up) | the world, streak, and a gold **Light the lamp** button |
| resting | daytime, or tonight already kept | the world, streak, "Ready at 6:30 PM" or "Rests until dusk" |
| night | the lamp is lit, before wake-up | the night painting, nothing else (clock and "Lamp lit" are in it) |
| morning | wake-up has passed | the sunrise and "Marigold reached port" |

The morning moment also covers a night the app hasn't resolved yet (it is asleep): the widget reads the same usage
ledger the monitor writes and tells the story itself. Lines are gentle by construction: a late ship is "nearly in",
a ship held offshore "waits offshore", a lamp that went dark is "out for a while". No streak is ever shown as 0:
no run reads "A new run begins" (D-13) or, for a brand-new player, "Your first night". Best run sits beside the
current one once it is 2 or more.

Bedtime comes first: "can the lamp be lit now?" is asked before the morning story is shown, as if any finished night were
already settled. A player who only ever uses the widget or the Control never opens the app, so an unresolved night or an
unseen morning would otherwise hide the button for good. The intent resolves the old night first (`refresh()`), then
lights the lamp. A finished night's *own* window never counts as lightable again, only a newer one.

### S-12 · Full-bleed painting, a few words with a scrim, one gold button
- Reference points: Apple's own Weather and Photos widgets (a picture to the edge, words over it) and Flighty's
  widgets (one status, nothing else). Gold stays reserved for light: the button is the only gold thing on a widget,
  because it *is* the lamp.
- `.contentMarginsDisabled()` and a black container: StandBy shows small widgets edge to edge and scaled up, so the
  picture must reach the edge; the views keep their own 12–14 pt inset for text.
- Over bright skies a black-to-clear scrim along the bottom keeps cream text readable (cream on the dusky top band of
  the sunrise palette is only 4.3:1; brief §2b).
- Voices: SF Rounded for labels and buttons, New York for the one line of story ("Marigold reached port"), as in the
  morning card. No weight below Medium.
- Small is a square, so its button spans the width and drops the icon so "Light the lamp" never truncates.
  Medium and Large have a bottom bar with the streak on the left and the button on the right. Large adds a quiet board
  under the picture; at night that reads like a departure board (Flighty): ship name, lamp state, a thin gold line the
  system fills as the ship nears port, and "In port by 6:30 AM".

### S-13 · Tinted and Lock Screen rendering
- `.accented` (a Home Screen tinted by the player's colour): the system flattens colour to one accent plus white, which
  would turn a full-bleed painting into a slab. So the widget switches to the mark and the words (lamp, streak, the live
  clock, the button), with `.widgetAccentable()` on the lamp, the clock, the button and the ship line.
  The button becomes an outline there instead of a gold fill.
- `.vibrant` (StandBy's red night mode, Lock Screen): the painting is kept. StandBy night mode maps *luminance*, and the
  night art is authored as a luminance ramp (brief §2a), so it survives.
- Lock Screen accessories are always marks: circular is the lamp in a ring that fills with the ship's voyage (system
  `ProgressView(timerInterval:)`); rectangular is "Lamp lit 3h 12m", the ship's name and a thin voyage line; inline is one
  line of text with a symbol. Before bedtime the circular and rectangular ones hold a `Button(intent:)`. **Unverified:**
  whether Lock Screen accessory buttons run the intent after unlock the way Home Screen ones do (WidgetKit documents
  interactivity on the Lock Screen from iOS 17, but this can't be tried in the simulator here). The widget's `widgetURL`
  (`nightstand://light`) is the fallback: tapping opens the app on the lighting ceremony.
- The tinted behaviour is reasoned from Apple's rendering-mode documentation, not observed (no simulator in this pass);
  the coordinator should look at `.accented` and `.vibrant` once the real art is merged.

### S-14 · Timeline: lay out the whole night, reload rarely
Entries are free; only reloads count against the daily budget. So `LighthouseTimeline.entries` lays out every moment
that changes how the widget looks, in one go, then policy is `.atEnd`:
- when lighting opens (4 h before bedtime), when the sky turns to dusk (2 h before), at bedtime, when the sky warms
  (45 min before wake), at wake-up, and 45 minutes after;
- while the lamp is lit, every 30 minutes through the night (the safety net: the ship and clock move on their own
  between entries, but a fresh entry re-reads the lamp), plus the moments a spell ends by itself (a flicker steadies,
  a dark lamp is relit) and a late ship's arrival.
While a finished night is still unresolved (or its morning unseen) the timeline also carries the *next* evening's
lighting, dusk and bedtime entries, for the widget-only player above.
A tonight-not-lit timeline is about 6 entries; a lit night is about 20. If every entry is already in the past (a night
nobody has opened the app to resolve, long after wake-up), the policy is a 30-minute wait so the system doesn't spin on
an empty timeline. The app reloads timelines whenever the game changes (lighting, a usage event, morning), which is
what really keeps the lamp state fresh.
The ship's position is *not* fed through entries: the widget draws `.still` and the scene moves with system timers.
That means no fallback exists if timers don't advance in widgets; that's an easy simulator check for the coordinator.
Verified by a macOS harness against the real rules: every `SurfaceScenario` resolves to the intended moment at 48 different
clock times (including bedtimes before noon), and the dark-lamp night produces the relight entry.

### S-15 · "Night Clock": a second widget for StandBy
D-16: StandBy shows a Live Activity's *minimal* view first, and whether the full painting persists overnight is a device
question. A small widget is a different way onto the nightstand: StandBy shows it full-bleed, stays put, and the live clock
ticks by itself. "Night Clock" is the night painting with its big clock in every moment, not only while the lamp is lit:
unlit it is a dark scene captioned "Tap to light the lamp" (one tap opens the lighting ceremony), and after wake-up it
keeps the clock and says "Marigold reached port", because a clock you can't read at 6:31 isn't a clock. Small and Medium.

### S-16 · Samples are real situations
`LighthouseEntry.sample(_:)` builds its own sleep schedule around "now" so each scenario really *is* what its name says
(first evening, dusk, mid-night steady, dim and dark with a real usage ledger, morning with a resolved `NightResult`,
a 20-ship town in daytime), not a canned picture. They drive Xcode previews (`Widgets/WidgetPreviews.swift`) and
should drive the in-app gallery.

### S-17 · VoiceOver
Where a widget has no button, it reads as one sentence ("The lamp is lit. Marigold is sailing for port. 4 nights in a
row.") instead of a pile of timer fragments. Where there is a button ("Light the lamp"), the elements stay reachable.

---

## Review pass

### S-18 · A finished night the app hasn't resolved is settled by the app's own engine
S-11 let the widget tell the morning's story from the ledger itself, but it guessed the outcome from the *worst
lamp*, and read the streak from progress the app hadn't updated yet. Both were wrong in ways a player would see:

- From wake-up until the app ran, the streak read "A new run begins": `displayedStreak` compares tonight's key with
  the last *resolved* night, which is two nights back until the app resolves last night.
- A lamp lit late (under 75% of the window covered) or a night cut short reads "reached port" from a steady lamp,
  while the app scores it "waited offshore".

`LighthouseEntry` now resolves a copy of the state with `NightEngine(calendar:clock: FixedClock(entryDate)).resolveIfDue`
(the call the app makes) whenever the active night's wake-up has passed, and keeps the returned `NightResult` and the
copy's state. The morning moment's outcome (including coverage), ship name and arrival come from the result
(`result.arrival`, the outcome-based `Voyage.arrival`), and the streak, best run, ships in port and the world picture from
the copy. Nothing is re-implemented, so the widget and the app cannot drift apart; the old outcome-from-peak-lamp
function is gone. "Can the lamp be lit now?" is asked of the settled copy too, with the existing rule that a night's own
window never counts as lightable again. The result is worked out once per entry, when it is made.
While the night is still running the voyage bar keeps using the lamp (matching the Live Activity); only the verdict
after wake-up is the scored one.

### S-19 · The widget comes back for the ledger all night
The monitor extension writes usage to the ledger but must not link WidgetKit (memory ceiling), and nothing else runs
overnight, so S-14's one long timeline ending `.atEnd` meant a lamp that dimmed at 2 am stayed "steady" on the Home
Screen until morning. While a night is lit (before wake-up) the policy is now `.after(next half-hour beat)`, never
later than wake-up, and a beat less than a minute away is skipped. Each return lays out a fresh timeline from a fresh
ledger. The 30-minute entries stay as the safety net if the system delays a reload (about 16 reloads a night). After
wake-up, and when no night is lit, the policy is as before (`.atEnd`, or a 30-minute wait if every entry is past).
The signature is unchanged: the policy reads the active night from the entries' own state.

### S-20 · The timeline knows when a late ship arrives
For an unseen morning the timeline now carries the night's wake-up and `result.arrival`, so "Marigold is nearly in"
turns to "reached port" at the arrival with no reload. For a night still unresolved it carries the *scored* arrival
(from the settled result), not the lamp's, which differs for a late-lit night.

### S-21 · No empty-slot copy, and the game's own mark on the button
`shipsInPort` returns nil before the first ship instead of "No ships yet"; the captions and the board simply leave the
line out. The "Light the lamp" button uses `LighthouseGlyph` (it takes the button's ink, or the system tint) instead of
an SF Symbol, hidden from VoiceOver so the button still reads "Light the lamp".
