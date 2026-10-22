# Shell pass: decisions

Onboarding, Settings, the keeper's log, the debug menu and the surface gallery, plus `NightstandApp.swift`.
Ids are local to this file (S-nn); references to D-nn point at `DECISIONS.md`, and "brief" is
`docs/research/design-brief.md`.

## Shared look

### SH-01 · Shell screens use their own tokens (`DS.Shell`), built on text styles
`DS.Font` is fixed-size. The brief (§3) asks for Dynamic Type, and Settings and onboarding are the screens most
likely to be read large, so the shell screens use `.system(.body, design: .rounded)` and
`.system(.title, design: .serif)`. SF Rounded for controls and labels, New York for titles and anything read
like a page. Tokens live in `Settings/DesignSystem+Shell.swift` under the `Shell` namespace so they can't collide
with another pass's `DesignSystem+…` file. SF Mono only appears in the debug menu (brief §3).

### SH-02 · Controls are sage, never gold
The app's accent colour is lamp gold, but the brief says gold is for light sources only (§2c, Do list: "reserve the
brightest step and lamp gold for light"). Toggles, pickers and links are tinted sage `#8FA98B`, the brief's single cool
note (7.2:1 on the shell background). Gold appears in the shell only where something is literally a light: the
window arc on the schedule dial ("the hours the lamp keeps") and the lamp dots in the scoring explainer and log.
Primary buttons are a pale moonlight pill with ink text.

### SH-03 · Shell screens are always dark
Settings, log, debug and onboarding set `preferredColorScheme(.dark)` and sit on `#0C0B10`, a black with a trace of
violet. It reads as a dark room rather than a void, and it keeps the system DatePicker and Toggle in their dark
forms next to the night scene. Pure black stays reserved for the night scene itself.

## Item 5 · Schedule settings

### SH-04 · The window is a dial, with exact pickers underneath
The window is set on a 24-hour dial with two handles (moon = bedtime, sunrise = wake), modelled on Apple Health's
sleep schedule, with compact time pickers below for exact minutes and for VoiceOver (the handles are also adjustable
in 15-minute steps). Why a dial: the game's one rule is "success is measured against your window", so the window is
drawn as the thing the lamp keeps. Noon is at the top and midnight at the bottom, so a normal night sits in the lower
half like a cradle, with sunrise on the left and sunset on the right as seen facing south. Handles snap to 5 minutes
with a selection tick (if Haptics is on).

### SH-05 · An invalid window is explained, not rejected
`SleepSchedule.isValid` (4–13 h) gates saving, but the dial never refuses a drag: it stays where the finger is, the
arc dims, and one calm line says "Pick a window between 4 and 13 hours." (numbers read from `GameConstants`). The
previously saved window stays in force until the draft is valid. No red, no alert (brief §8).

### SH-06 · Saving is debounced; changes apply from the next night
The window is saved half a second after the last change (and on Done / disappear), so dragging the dial doesn't
rewrite the shared state and reload every widget on each step. An active night carries its own window
(`ActiveNight.window`), so a schedule change never alters a lit night. The footer says so when the lamp is lit.

### SH-07 · The scoring explainer is generated from `GameConstants`
"How nights are scored" reads its minutes from `flickerAfter` / `dimAfter` / `darkAfter` so the copy can't drift when
a threshold is tuned. It ends with "Nothing is ever lost. Ships and everything you've built stay." (D-11, D-13; tone
from Gentler Streak, brief §6).

### SH-08 · Re-opening Screen Time setup can't switch it off
In Settings, `ScreenTimeSetupView` finishing with `false` leaves `screenTimeConfigured` as it was. Backing out of the
sheet must not discard a working selection; access is revoked in the system Settings app. Onboarding, by contrast,
records exactly what the view reports.

### SH-09 · Swapping sheets goes through `Router.swap(to:)`
Settings → debug, debug → gallery and Settings → log all replace one `router.sheet` item with another. Assigning a
new item to a showing `.sheet(item:)` is unreliable, so `Router.swap(to:)` (in the shell's own file, an extension of
the frozen `Router`) closes, waits 450 ms for the dismissal, then opens.

## Keeper's log

### SH-10 · The log stores the story as written
`NightLogEntry` (SwiftData) mirrors `NightResult` and adds the three story lines, the unlock line and the keeper's
note, generated once by `MorningStoryWriter` when the night is recorded. Opening a page shows that text; it is never
recomputed, so tuning the story tables later can't rewrite someone's history. Enums are stored as raw values to keep
the store easy to migrate. There is no `VersionedSchema` yet: Stage 1 has one schema, and adding one later is
additive.

### SH-11 · The sink is installed before the model exists
`NightstandApp.init` creates the container, sets `NightLogRecorder.sink`, backfills, and only then touches
`AppModel.shared`. `model.refresh()` (from `.task`, scene activation, or a LiveActivityIntent that launches the app
in the background) is what records a night, so the first resolved morning is always written. The sink captures the
container, not the model. Recording dedupes by an explicit fetch on `id` (a night can resolve from the intent and the
app), not by relying on `@Attribute(.unique)` upsert. When the log is empty it is backfilled from
`state.recentNights`, oldest first.

### SH-12 · The store is app-private and can't stop launch
`groupContainer: .none`: with an App Group entitlement SwiftData would otherwise move the store into the group
container, which exists only to share game state with the extensions (D-05). If the on-disk store fails to open, the
log falls back to memory (it lasts one session) rather than crashing; the game never depends on the log.

### SH-13 · The logbook records, it never grades
Newest first, grouped by month (a night is filed by the evening it began, so one lit on 31 Oct and ended on 1 Nov stays in October), one line per night: a date and the ship's line from the story ("The Marigold
reached port.", "The Marigold is waiting offshore."), with a lamp glyph for how the night went (steady, flickering,
dim, or a hollow ring for a ship left waiting). A header sets this run beside your best run, your own history
(Gentler Streak, ADA 2024; D-13). A page shows the story in New York with loose leading, the keeper's note, and
neutral facts ("No phone use" or "Phone use 3 min", never a verdict). Debug fast-forward nights are labelled
"practice night". An empty log invites rather than lists: "Light the lamp tonight and the first page is written in
the morning."

## Item 6 · Debug menu and surface gallery

### SH-14 · Debug actions map 1:1 onto `AppModel`
Fast-forward → `lightLamp(fastForward:)`; flicker / dim / dark → `simulate(_:)`; jump to morning →
`jumpToMorning()`; reset → `resetAll()` behind a confirmation. Buttons that don't apply are dimmed (simulate and
jump need a lit night; fast-forward needs an unlit one) and say why in the footer. Fast-forward and jump close the
sheet, because the night or morning screen is the point. Simulate keeps it open so the read-outs show the lamp
change. Reset also clears the keeper's log and closes the sheet (the app returns to onboarding). The read-outs
tick every second (lamp level, wake-in, ledger total, voyage end, progress numbers, detector) in SF Mono.

### SH-15 · The gallery renders the real views at real sizes
`SurfaceGalleryView` uses the same `LighthouseWidgetView` / `NightActivity*View` types the extension uses, never
copies, so what passes here is what ships. Sizes: Lock Screen 374×160; StandBy as that view ×2 in a black 852×393
frame (horizontal scroll); systemSmall 158×158, medium 338×158, large 338×354; accessory circular 72×72,
rectangular 160×72, inline one line; Dynamic Island compact 250×37, minimal 37×37, expanded 370×160. I added the
StandBy first presentation (the minimal view at ×3), because D-16 says that is what StandBy shows first.
One section per `SurfaceScenario`, each labelled with its name and size so a screenshot documents itself.

### SH-16 · "Red night" is an approximation, accessories are always monochrome
The Colour / Red night control applies `standByNightMode()` to every surface (grayscale mapped to red on black).
Lock Screen accessory widgets are rendered by the system in a vibrant monochrome style that can't be reproduced
in-app, so they are always shown in grayscale on a stand-in wallpaper, and red under Red night. A scenario bar jumps
to any section, and a labels toggle hides captions for clean screenshots.

## Item 8 · Onboarding

### SH-17 · Four screens, no swipe
The brief's flow (§7), with copy kept to a line. There is no swipe pager on purpose: it would let someone swipe past
an invalid window. Moving on is the button; Back is the chevron. Pages cross-fade with a small horizontal drift
(just the fade under Reduce Motion), and four dots show where you are.

### SH-18 · The lamp lights itself, then the words arrive
Screen 1 shows only "Nightstand" and "Put your phone down. The lamp keeps watch." Over ~4 s the lamp catches, then the
title, the line and the button arrive one after another. The unlit scene sits underneath and the lit one fades in
over it, so the lamp visibly catches however the art animates between lamp levels. Reduce Motion shows it all at
once, on a still frame. No sound, because a first launch shouldn't be a surprise in a quiet room.

### SH-19 · Success is measured against your window, said once
Screen 2: "A good night is the lamp burning through your window, and nothing more." The dial and pickers use
`SleepSchedule()` defaults (22:30 to 06:30). Continue is disabled for an invalid window, with the calm note from
SH-05. Sound and Haptics sit here, before play begins (Pine Hearts, ADA 2026 Inclusivity: ease sensory feedback up
front), and take effect immediately; switching one on plays `Feel.tick()` so it can be tried. Reduce Motion is the
system setting and is honoured everywhere, so it has no toggle of its own.

### SH-20 · The StandBy mock is honest
Screen 3 draws a phone on a stand on a nightstand, glowing red. Its screen is the real `NightSceneView` at its design
size (374×160), scaled to the share of the display StandBy gives the Lock Screen view (2× on an 852-wide screen),
through `standByNightMode()`, frozen at 2:14 in the morning. It leans back a few degrees so it reads as a phone on a
stand, not a monitor. Three steps arrive one by one: "Charge it. Turn it on its side. Leave it be." Then two plain
notes: only always-on iPhones stay lit all night (others wake on a tap or when the room brightens), and in-app mode
works without a stand (spec: StandBy display; D-16).

### SH-21 · Screen Time asks why before it asks, and has a way out
Screen 4's headline is the brief's promise, "Nightstand counts minutes, never what you do" (Opal, ADA 2025 finalist,
is the closest precedent for a Screen Time prompt that explains the benefit). The detection pass's
`ScreenTimeSetupView(onFinished:)` fills the page; its result goes to `screenTimeConfigured`, then
`completeOnboarding(schedule:)`, and the root view swaps to Home. A quiet "Not now, use in-app mode" sits underneath
so the player can always leave without Screen Time (see apiRequests: this duplicates a skip the view may also offer).
