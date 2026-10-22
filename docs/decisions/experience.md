# Experience pass — design decisions

Home, the in-app night, the morning ceremony, the world view, and Feel (sound + haptics).
Each decision gives its reason; "brief" means `docs/research/design-brief.md`.

---

## Home (day / dusk)

### X-01 · The world is the home screen
The diorama fills the screen edge to edge, and everything else is pushed to the edges: one line of
progress at the top, the lamp low and centered. Alto's Odyssey (ADA 2018) and Monument Valley
(ADA 2014) both treat the painting as the interface; the brief's lesson is "taking things out".
There is no tab bar, card or list on top of the world. After "Good morning" the player lands here,
so the new piece is seen *in the world* rather than in a separate screen.

### X-02 · Shade only at the edges, cream for notices
White text sits on soft top and bottom gradients (42% and 50% black), plus a faint text shadow,
so it reads on any sky the art pass paints. The middle of the painting is never dimmed. Notices
(e.g. "Turn on Live Activities…") use a cream card with ink text (12.8:1), so they stay readable
on any sky. They are dismissed with an ✕, never by a timer, so they can't vanish before they're read.

### X-03 · Header copy
- `N nights in a row` (`1 night in a row` for one), with `Best N · N ships in the harbor` below,
  plus `· N waiting offshore` when a ship is anchored out there.
- With no run under way: "Welcome, keeper" for a new player, otherwise "A new run begins". The
  wording comes from the brief's copy list and Gentler Streak (ADA 2024): the reset is a fresh
  start, and the best run is always shown beside it.
- The headline uses the model's `displayedStreak`, so a skipped night reads as a new run straight
  away, without waiting for a night to resolve. It never says "streak lost".

### X-04 · Light the lamp: press and hold, a ring fills
The control is modeled on the (Not Boring) Habits check-in (ADA 2022): it takes a hold, the hold
is answered by sound and haptics, and so it feels deliberate. The control is a dark glass disc with
a warm core. Holding it for 0.9 s fills a gold ring and brightens the core, while
`Feel.lightingProgress` raises a continuous haptic hum (intensity rises as p^1.6: soft at first,
building toward ignition). Lamp gold appears only here and in the light itself (brief §2).
- Letting go early unwinds the ring with a critically damped spring and stops the haptic hum.
- A tap that is too short shows "Keep holding" for a moment, a hint rather than an error.
- VoiceOver users get the same action as a single activation ("Light the lamp", a button). The hint
  explains why the lamp isn't available when it can't be lit.

### X-05 · Ignition ceremony, then the night
At ignition there is one transient haptic and one warm bell note. Then three things play out:
- a gold bloom spreads from the control (1.2 s, ease-out);
- a single beam sweeps across the sky (2 s, ease-in-out, starting at 0.35 s);
- the screen fades to black (from 2.35 s to 3.0 s).

Only then does the app call `model.lightLamp()`. `lightLamp` changes the phase as soon as it
writes the night, so calling it first would cut the ceremony off mid-sweep. Because Home ends on
black, the hand-off to the black night view is invisible. If lighting fails (availability changed
during the 3 s), the overlay fades away and a notice explains why in a sentence.

The ceremony runs on a timeline (time since ignition, drawn in one `Canvas`), not on chained
`withAnimation` calls. That makes the timing exact and lets it survive re-renders. The beam starts
at the control, not at the painted lighthouse: the art pass is drawing that lighthouse in parallel,
so its position is unknown, and the control is the player's own lamp anyway. The diorama's `lamp`
also switches to `.steady` at ignition, so the painted lamp lights too.

Under Reduce Motion the ceremony is two cross-fades (the light comes up, then the screen goes to
black) and there is no sweep.

### X-06 · Availability lines
| State | Line | Control |
|---|---|---|
| `.ready` | Hold to light the lamp | enabled |
| `.tooEarly(opensAt)` | The lamp can be lit from 6:30 PM | disabled (dim core, faint ring) |
| `.alreadyKept` | The lamp rests until dusk | disabled |

Under these is the schedule line, "Bedtime 10:30 · Wake 6:30", with no AM/PM because context makes
it obvious; tapping it opens Settings. None of these lines is a countdown, in line with the brief's
"no countdowns".

### X-07 · Entry points: three round buttons, no labels on screen
World (map) and Keeper's Log (book) sit either side of the lamp, and Settings (gear) is at the top
right. Debug (ant) appears there too in DEBUG builds or when `showsDebugMenu` is on. Every button
has an accessibility label. Icon-only round glass buttons keep the painting uncluttered.

### X-08 · Debug builds can always light the lamp
When the real lamp can't be lit (it's daytime) and debug is allowed, the hold lights a
**fast-forward** night instead, with an explicit caption: "Debug · hold for a fast-forward night".
This way the whole ceremony, the night and the morning can be tried in the simulator at any hour.
In Release builds this happens only when the player has turned on `showsDebugMenu`; otherwise the
control stays disabled outside the lighting window. A long-press context menu was rejected because
it would fight the 0.9 s hold.

## Night (in-app night mode)

### X-09 · A black screen that asks nothing
The night view is the night scene full screen on pure black. The status bar and home indicator
are hidden, the idle timer is disabled while it's showing and restored when it goes, and the
color scheme is dark (so the debug sheet and the confirmation are dark too). It makes no sound, no
prompts and no badges. The brief: "The night itself is silent"; the ideal night has no phone use.

### X-10 · One tap, two faint controls, four seconds
A tap shows "End the night" (and "Debug" when allowed) as hairline capsules at 62% white. They fade
away after 4 s. Under VoiceOver they stay visible, because an invisible control is unreachable.

### X-11 · Ending the night tells the truth, gently
The confirmation works out what ending *now* would mean, using the same `NightScoring` rules that
will score the night:
- inside the wake grace: "The ship is nearly in. She'll still make port on time."
- coverage 75–90% (or a dim lamp): "The ship would come in late, but safe."
- below that, or after a dark spell: "The ship would wait offshore, safe, for your next good night."

The buttons are "End the night" and "Keep the lamp lit". There is no destructive red, because
nothing is destroyed: a bad night never sinks the ship (spec, D-11).

### X-12 · Fast-forward nights live on one scene timeline
A fast-forward night runs in real compressed time (1 real minute = 1 hour). The scene should show
the player's own bedtime moving at that rate. `InAppNightTimeline` maps every date given to the
scene onto one timeline: the voyage, wake-up, the current moment (`at:`), the clock
(`.fixed(...)`) and the caption's "Lamp lit" anchor. If any one of them were left in real time, the
ship and the clock would disagree. Lateness past wake-up is *not* compressed: a ship that is 75
minutes late reads 75 minutes late on the scene clock. Real nights pass `at: nil`, `clock: .live`
and `.litSince(litAt)`, and the voyage runs `litAt...voyageEnd`, the same as the Live Activity.

### X-13 · The morning arrives by itself
The night view calls `model.refresh()` every 15 s and once more exactly at wake-up. It also
refreshes whenever the usage ledger changes, so debug flicker, dim and dark show on the lamp (and in
the Live Activity) straight away. A fast-forward night therefore turns into the morning on its own,
within a second of its compressed wake-up.

## Feel (sound and haptics)

### X-14 · Three synthesized sounds, all in D major
Every sound is generated in code: an `AVAudioEngine` with one `AVAudioSourceNode` per sound, built
from sine partials with exponential decay. There are no audio files.
- **Bell** (lamp lit): A4, ≤ 600 ms. Bell-like partials (a hum an octave below, an octave above, an
  inharmonic shimmer at 2.76×) die quickly and leave the fundamental ringing. One note, no melody
  (brief §5).
- **Sunrise pad**: a D add9 chord (D4, A4, E5, F♯5) that swells and recedes in 3.8 s. The notes
  enter at uneven gaps (0, 0.17, 0.41, 0.62 s) so the pad never sounds metronomic; this follows
  Alto's Odyssey's score, which has no standard time signature. Each note has a detuned twin
  (±0.6 Hz) that beats slowly, for warmth.
- **Unlock chime**: D5 then A5, 170 ms apart, soft.

All three share one key, so the bell, the sunrise and the chime sound like one world. The render
block owns its voice: only the audio thread advances the frame counter, so there are no locks and
no allocation on the render path. The node is built in a `nonisolated` function so the real-time
closure never inherits main-actor isolation. The engine stops 1 s after the last sound.

### X-15 · `.ambient`, and silence at night
The audio session is `.ambient`: it mixes under the player's music or podcast, never interrupts
it, and obeys the silent switch. `Feel` also refuses to play any sound while the phase is `.night`,
even though the night view never asks it to.

### X-16 · Haptics: one hum, a handful of soft taps
- `lightingProgress`: one continuous event driven by `hapticIntensityControl`, plus a slight rise
  in sharpness, so the hum tightens as the lamp gathers. Updates are throttled to changes of 0.02
  or more.
- `lampLit`: one transient (0.85).
- `sunrise` (0.4) and `cardLanded` (0.5): soft, low-sharpness taps, as the brief asks: two soft
  haptics in the morning.
- `pieceUnlocked`: one soft tap with the chime.
- `tick`: a light tap on buttons.

Every haptic path checks `supportsHaptics` (false in the simulator) and fails silently.
`isAutoShutdownEnabled` lets the Taptic Engine sleep between moments.

### X-17 · Preferences and Reduce Motion
`Feel` reads `soundEnabled` and `hapticsEnabled` from `AppModel.shared` at the moment it plays, so a
change in Settings applies at once. Under Reduce Motion the sensory feedback is eased as well,
following Pine Hearts (ADA 2026), which eases "motion and sensory feedback": taps are 40% softer
and the hold hum tops out at 0.45 instead of 0.8. Sound is unchanged, since it has its own toggle.

## Morning ("While you slept")

### X-18 · The scene speaks first, then the card
The ceremony runs in two acts.
1. The morning scene plays alone for 3.5 s: the sky warms, the sun clears the sea, the ship docks
   (or anchors offshore), the keeper stretches, and any new piece settles in. `Feel.sunrise`
   (pad swell and a soft tap) starts it.
2. After a 0.4 s pause the card rises on a critically damped spring. Its three lines follow
   0.25 s apart. `Feel.cardLanded` fires once the spring has settled. Then come the unlock line
   (with the chime and one soft tap), and finally the log, the stats and "Good morning".

The card waits for the scene so that nothing covers the moment the light pays off, which is the
reason the app exists. Total time to the full summary is about 5.3 s, and a tap anywhere skips
straight to it. This order follows the brief §5 (sky 1.8 s, sun 2.2 s, card after 0.4 s, lines
0.25 s apart, two soft haptics) and Alto's Odyssey's unhurried pacing.

### X-19 · `reveal` is driven frame by frame, linearly
`MorningSceneConfiguration.reveal` is a plain `Double` inside a value we hand to the art pass's view.
`withAnimation` would interpolate it only if that view were `Animatable`. So the morning view drives
it from a `TimelineView(.animation)`: elapsed / 3.5 s, linear, and it pauses at 1. The art maps its
own sub-ranges (0.35 sun · 0.65 ship · 0.85 keeper · 1 new pieces) and eases each element itself; an
extra curve here would shift those milestones.

### X-20 · A floating card; the painting slides up to make room
The card is a "small rounded card" (spec): cream `#FFF6EA` paper, ink `#3F2630`, 30 pt continuous
corners and 28 pt margins, floating 14 pt from the edges. As it rises, the scene slides up by half
the card's height (at most 24% of the screen), so the harbor stays in view above it. In landscape
the card sits on the trailing side and the scene slides left. The card stays in the layout from
the start (hidden off-screen) so its size is known before it moves. That way there is no jump, and
the Reduce Motion path can place the scene from the first frame. The text scrolls only when Dynamic
Type or a long story needs it; "Good morning" stays pinned below the text.

### X-21 · Typography on the card
"While you slept" is set in New York Semibold 30. The three story lines are New York Regular 20 with
5 pt extra leading, because loose leading helps longer passages (HIG). The keeper's log is New York
16 at 85% ink under a small "Keeper's log" label in SF Rounded 13. All sizes are `@ScaledMetric`, so
the card follows Dynamic Type. The button is an ink capsule with cream text; lamp gold stays
reserved for light.

### X-22 · One quiet celebration
The unlock line ("New on the cliff: a blue cottage.") comes with a small sage mark showing the
piece's kind: a sailboat, waves, a house or a leaf. The mark settles in from 40% scale with no
overshoot as the text un-blurs, together with the two-note chime and one soft tap. Sage is the
palette's only cool note, so "new" stands apart from the warm story without the lamp's gold. There
is no confetti, and at most one celebration per morning (brief §5, §8).

### X-23 · Stats leave out zeros
The stats are `N nights in a row · N best run · N ships in the harbor`, each a number over a small
label, in the style of Flighty's one-value-one-label rows. A zero is never shown as a loss: after a
dark night the first number becomes the ship **waiting offshore**, which is a fact about a safe ship
rather than a broken run. A best run of 0 is left out. Gentler Streak's encouraging tone (brief §6)
is the model.

### X-24 · Calm path: Reduce Motion and VoiceOver
Under Reduce Motion the scene is painted fully revealed behind a pre-dawn veil, which cross-fades
away over 1.2 s. The card fades in rather than rising, and lines fade without sliding. There are no
springs. VoiceOver gets the same calm path (a long visual build-up only delays the words), and
accessibility focus moves to "While you slept" when the card appears. The scene has an accessibility
description of the outcome ("The Marigold is docked in the harbor") and a "Show the summary" action.

### X-25 · The story tables needed no changes
Every outcome's copy comes from `MorningStoryWriter`, unchanged. Reviewing the tables against the
brief's tone: the worst case reads "The light went out for a spell. The Marigold anchored to wait for
light. She'll come in with your next good night." That is gentle, so Core is untouched.

## World

### X-26 · The world is a keepsake, not a checklist
The world view shows the diorama large (half the screen, live sky for the time of day, the lamp lit
if a night is under way), the stage title ("A little harbor") and a one-line summary ("9 ships have
come home, and built 9 things."). Below that is a record that only looks back:
- **In the harbor**: the docked ships' names, in the order they came home. Waiting ships are always
  the newest indices, so the docked ones are ships `0..<docked`. Names repeat after 24, and each
  name is listed once.
- **Waiting offshore**, in italics, when relevant: "The Juniper is waiting offshore, safe and close.
  She'll come in with your next good night."
- **Built so far**: every piece in the order it arrived, grouped under its stage. Each piece is a
  sage mark on a thin thread that runs through the stage, with the morning it arrived (from
  `recentNights`) where that is still known.

It has no locks, empty slots, progress bars or "next unlock in…", per the brief's Don'ts, Finch
(Editors' Choice) rewarding a thriving world rather than a counter, and Gentler Streak. When all 24
pieces are built, it says "The town is complete, and still they come."

### X-27 · Cream paper for the morning and the world
The morning card and the world view share the cream paper and ink. Together they read like the
keeper's journal: warm, still and legible, set against the painting. The close button is the same
round glass button as on Home, sitting over the painting, because a navigation bar would cut across
the art.
