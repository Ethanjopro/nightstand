# Shell pass: decisions

Onboarding, Settings, the keeper's log, the debug menu and the surface gallery, plus `NightstandApp.swift`.
Ids are local to this file (S-nn); references to D-nn point at `DECISIONS.md`, and "brief" is
`docs/research/design-brief.md`.

## Shared look

### S-01 · Shell screens use their own tokens (`DS.Shell`), built on text styles
`DS.Font` is fixed-size. The brief (§3) asks for Dynamic Type, and Settings and onboarding are the screens most
likely to be read large, so the shell screens use `.system(.body, design: .rounded)` and
`.system(.title, design: .serif)`. SF Rounded for controls and labels, New York for titles and anything read
like a page. Tokens live in `Settings/DesignSystem+Shell.swift` under the `Shell` namespace so they can't collide
with another pass's `DesignSystem+…` file. SF Mono only appears in the debug menu (brief §3).

### S-02 · Controls are sage, never gold
The app's accent colour is lamp gold, but the brief says gold is for light sources only (§2c, Do list: "reserve the
brightest step and lamp gold for light"). Toggles, pickers and links are tinted sage `#8FA98B`, the brief's single cool
note (7.2:1 on the shell background). Gold appears in the shell only where something is literally a light: the
window arc on the schedule dial ("the hours the lamp keeps") and the lamp dots in the scoring explainer and log.
Primary buttons are a pale moonlight pill with ink text.

### S-03 · Shell screens are always dark
Settings, log, debug and onboarding set `preferredColorScheme(.dark)` and sit on `#0C0B10`, a black with a trace of
violet. It reads as a dark room rather than a void, and it keeps the system DatePicker and Toggle in their dark
forms next to the night scene. Pure black stays reserved for the night scene itself.

## Item 5 · Schedule settings

### S-04 · The window is a dial, with exact pickers underneath
The window is set on a 24-hour dial with two handles (moon = bedtime, sunrise = wake), modelled on Apple Health's
sleep schedule, with compact time pickers below for exact minutes and for VoiceOver (the handles are also adjustable
in 15-minute steps). Why a dial: the game's one rule is "success is measured against your window", so the window is
drawn as the thing the lamp keeps. Noon is at the top and midnight at the bottom, so a normal night sits in the lower
half like a cradle, with sunrise on the left and sunset on the right as seen facing south. Handles snap to 5 minutes
with a selection tick (if Haptics is on).

### S-05 · An invalid window is explained, not rejected
`SleepSchedule.isValid` (4–13 h) gates saving, but the dial never refuses a drag: it stays where the finger is, the
arc dims, and one calm line says "Pick a window between 4 and 13 hours." (numbers read from `GameConstants`). The
previously saved window stays in force until the draft is valid. No red, no alert (brief §8).

### S-06 · Saving is debounced; changes apply from the next night
The window is saved half a second after the last change (and on Done / disappear), so dragging the dial doesn't
rewrite the shared state and reload every widget on each step. An active night carries its own window
(`ActiveNight.window`), so a schedule change never alters a lit night. The footer says so when the lamp is lit.

### S-07 · The scoring explainer is generated from `GameConstants`
"How nights are scored" reads its minutes from `flickerAfter` / `dimAfter` / `darkAfter` so the copy can't drift when
a threshold is tuned. It ends with "Nothing is ever lost. Ships and everything you've built stay." (D-11, D-13; tone
from Gentler Streak, brief §6).

### S-08 · Re-opening Screen Time setup can't switch it off
In Settings, `ScreenTimeSetupView` finishing with `false` leaves `screenTimeConfigured` as it was. Backing out of the
sheet must not discard a working selection; access is revoked in the system Settings app. Onboarding, by contrast,
records exactly what the view reports.

### S-09 · Swapping sheets goes through `Router.swap(to:)`
Settings → debug, debug → gallery and Settings → log all replace one `router.sheet` item with another. Assigning a
new item to a showing `.sheet(item:)` is unreliable, so `Router.swap(to:)` (in the shell's own file, an extension of
the frozen `Router`) closes, waits 450 ms for the dismissal, then opens.
