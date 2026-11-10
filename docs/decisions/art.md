# Art decisions (build pass: art, roadmap item 3)

Everything in `Packages/NightstandKit/Sources/NightstandScenes/` is drawn in SwiftUI shapes and
paths: no images and no generated assets. To review the art, run
`cd Packages/NightstandKit && swift run SceneRenderer`, which writes PNGs of every surface to
`renders/` and prints the night contrast audit.

---

## A-01 · One world, many framings
The Lighthouse world has one fixed map, `Geo` in `Art/Geography.swift`. Its units are relative to
the lighthouse: the tower is 100 units tall, its foot is at x = 0, and the horizon is y = 0.
`WorldArt` places all 24 pieces in this map once. Each surface chooses only a framing
(`SceneCamera.night / .diorama / .morning`), so a cottage sits in the same spot on the Lock
Screen, in a widget and in the morning scene.
*Why:* the world feels like one real place across the app. It is also the only way "every stage
looks composed" can hold at every aspect ratio from 158×158 to 852×393.

## A-02 · Lighthouse on the right, open sea on the left
The cliff and lighthouse sit at about 78% across the wide night framing. The sea, and the ship's
route along the horizon, lie to the left, and the ship sails **left → right** into the cove
under the cliff.
*Why:* `TimerGlide` and the other timer wipes can only move left → right. Mirroring them with
`scaleEffect(x: -1)` has not been tested on the Lock Screen, so the geography follows the
primitive. Moving left to right also reads as progress, like a progress bar, which fits a
voyage toward home.

## A-03 · Night composition (Lock Screen band, StandBy)
- **The clock takes the open sky top-left.** It is SF Rounded Medium with `monospacedDigit`,
  sized at 0.46 × the band height, which is ≈ 74 pt in the 160 pt band (brief §3 asks for
  ~76). The caption sits right under it at 0.104 × the height, ≈ 16.6 pt. Both scale with the
  height, so StandBy's 2× view keeps the same proportions. Margins are 14 pt at 160 pt and
  scale the same way.
- **The horizon is low (71.5% down).** The tower is 37.5% of the band height, which is 60 pt in
  the Lock Screen band: the size at which the silhouette has to read.
- **The beam falls down onto the water.** Its upper edge is 24° below horizontal and its lower
  edge 43°. A horizontal beam would cut through the clock. Angled down, it passes under the
  digits and the caption and lights the water where the ship is heading.
- **The headland is a band, not a block.** Its foot meets the sea at y ≈ +64, so calm water
  lies in front of it at every framing. An earlier version ran the cliff to the bottom edge,
  and it swallowed the lower right of every widget.
- **The bottom edge fades to black.** A vignette over the last 16% of the height lets the
  painting float in the black that StandBy extends into the bezel. Brief §4 says "Fade the
  sea to black and contain the scene in a shape". Nothing important sits in the fade.
- Left out at night: the far headland (it read as a smudge at the left edge), clouds, kites,
  particles of any kind, and any text in the art.

## A-04 · Night palette: authored by luminance, then given a hue
`standByNightMode()` is `grayscale(1)` followed by `colorMultiply(1, 0.13, 0.08)`, and the real
night mode likewise keeps only luminance. I measured this in a render: sea `#7C4157` came out
as `(79, 10, 6)`, which is exactly Rec. 709 luma of the sRGB values. Under that filter the
brief's in-app ramp collapses:

| brief step | colour vs black | after red filter |
|---|---|---|
| N2 sea `#560C09` | 1.45 | **1.06** |
| N3 cliff `#85150F` | 2.11 | **1.14** |
| N4 tower `#B52219` | 3.21 | **1.26** |
| N6 clock `#FF5240` | 6.53 | **1.84** |

Even pure white tops out at 5.48:1 after the filter. So the night steps are chosen by grey
value and then given a warm ember/plum hue. Gold is kept for light.

| role | hex | grey | colour vs black | red mode |
|---|---|---|---|---|
| sky | `#000000` | 0 | 1.00 | 1.00 |
| cliff (darkest mass) | `#62464F` | 77 | 2.51 | 1.36 vs sky |
| sea | `#8A6C7A` | 115 | 4.51 | 1.33 vs cliff, 1.81 vs sky |
| far-sea band | `#9C7E8A` | 131 | 5.76 | 2.09 vs sky (crisp horizon) |
| tower | `#E8A08A` | 179 | 9.83 | 2.15 vs cliff, 2.92 vs sky |
| tower stripe | `#BC6E5C` | 132 | — | 1.49 vs tower |
| tower, lamp out | `#6E525C` | 89 | 3.02 | 1.47 vs sky ("barely visible") |
| caption | `#FFE2D4` | 231 | 17.1 | **4.60** |
| clock | `#FFEBDF` | 238 | 18.2 | **4.85** |
| lamp core | `#FFF6E2` | 246 | — | the single brightest thing |
| lamp gold (beam, windows) | `#FFC857` | 203 | — | 1.89 vs walls |

Decisions inside the ramp:
- **The largest masses take the darkest steps.** The cliff sits below the sea, the reverse of
  the brief's N2/N3 order. That gives the classic night silhouette, where land is darkest and
  water catches the sky, and it lets the lit tower stand off the land by 2.15:1.
- **The sea and cliff are desaturated** (dusty plum and grey-mauve). At the same grey value, a
  saturated rose reads as brighter and pinker, not as night water.
- **Clock and caption are warm near-white.** That is the only way to clear 4.5:1 after the red
  filter. In colour it reads as a soft lamp-lit white, not a red LED.
- **The brightest step covers about 6% of the band, not ≤ 2%.** The ~76 pt clock alone covers
  that much. The 2% guidance is honoured for *light*: only the lamp core is brighter than the
  clock.
- Every check is automated. `NightContrastAudit` (Art/ContrastAudit.swift) prints them on each
  renderer run, and all currently pass.

## A-05 · Hand-drawn from imperfect geometry (brief §1)
This follows Old Man's Journey, Gibbon: Beyond the Trees and grug.
- Every outline is `Path.hand`: vertices nudged by a **fixed-seed** SplitMix64 wobble, and
  corners softened by a curve that starts part-way along each edge. `round` ≈ 0.2–0.35 gives
  the cut-paper corners on houses and hulls; 1.0 melts rocks and cliffs into pebble shapes.
  Seeds never change, so nothing shimmers between frames, renders or devices.
- The tower's sides bow outward (`bowedQuad`). Its two bands differ in height and are each a
  hair off level. A sliver of shade on its right side gives volume without a gradient.
- There is one detail stroke weight (1.5 units, scaling with the world). Strokes are converted
  to fills, and large masses have no outline.
- There are at most five flat layers: sky, sea, cliff + tower + world, foreground rock, light.
  The only fill gradients are the sky and the light (beam, halos, sun).
- Soft light comes without blur. The beam is an `AngularGradient` across its width (a bell
  curve) masked by a `RadialGradient` along its length. Blur and other filters are unreliable
  in widget and Live Activity archives.

## A-06 · Lamp levels are shapes, not animation (brief §4)
| level | beam | halo | tower |
|---|---|---|---|
| steady | full soft wedge to the water, glints where it lands | full | lit |
| flicker | 86% length, uneven (one soft stutter), a faint double 3.6° below; in the app it gutters | smaller | lit, right pane amber (`lampLow`) |
| dim | 46% length, narrower (27–38°), amber light, no glints; in the app it breathes | small, amber | lit low: both panes amber |
| dark | none | none | steps back to `#6E525C`, glass dark |

Flicker used to be broken by two hard gaps; on the device-size renders they read as black bars
across the beam, so they were replaced (2026-10-29). The glass now carries the level too, since it
is the part of the lamp that survives StandBy's red mode and the minimal view. `lampLow` (#FFC27A)
is checked against the lamp core and the ironwork in `NightContrastAudit`. Still surfaces never
show flicker (S-03), so the flicker changes are seen in the app, the gallery and renders.

## A-07 · What moves, and how
- **`.snapshot`** places everything from `at`, with no timers. This is what the renderer
  reviews.
- **`.animated`** (in the app) uses a few small `TimelineView`s around only the moving layers.
  Static layers are built once per configuration. The beam scans down and back across the
  water over 18 s and never rises into the clock. Wave crests drift ±3 units, three star
  groups breathe out of step, and the ship follows its progress. With
  `accessibilityReduceMotion` on, all of this holds still.
- **`.still`** (widgets, Live Activity) has no `TimelineView`, `Canvas` or `drawingGroup`.
  - **One `TimerGlide`** carries the ship's running light: a short gold dash on a thin wake
    line, from the left margin to the harbor mouth over the first 90% of the voyage.
  - **No hull `TimerSteps`.** A hull jumping in eight steps while the light glides smoothly
    would put the light ahead of and behind its own ship. At night you would see only the
    light anyway.
  - **`appears(at:)`** places the ship at its berth at `voyage.upperBound` and brings a faint
    dawn glow at wake − 45 min, matching `SkyTime`'s 45-minute dawn.
  - The clock is `SceneClockText(.live)`.
- **Live caption.** It changed from `Text(timerInterval:)`, which shows "3:12:05", to
  `Text(date, style: .relative)`, which shows "Lamp lit 3 hr, 12 min". The relative style moves
  once a minute after the first hour. A timer would tick every second all night (motion at
  night) and shows dashes on the Always-On display. Snapshots and the app use "Lamp lit
  3h 12m". **This needs a check on the simulator Lock Screen** (it is an Apple-provided style,
  so it should archive like the clock).

## A-08 · World growth: each stage fills its own zone
| stage | pieces | zone |
|---|---|---|
| lone light | — | lighthouse, cliff, sea, two bay rocks |
| ships | sloop, red fishing boat, schooner | the cove under the cliff, at anchor, each with one riding light at night |
| harbor | pier, pier lamps, boathouse, rowboat, breakwater, green beacon | the cliff's foot: quay, pier into the cove, breakwater in front |
| village | blue cottage, cliff path, garden, red-door cottage, windmill, crooked-chimney cottage | the plateau beside the lighthouse, the path down the face, the windmill on the rise behind |
| town | chapel, inn "The Lantern", lamplit lanes, fishermen's row, market square, ferry, clock tower, bunting, kites | the terrace (inn and square), the quay (the row), the back hill (chapel and clock tower over the roofs), the harbor (ferry), the sky (kites, by day only) |

Because the stages fill separate zones, the picture grows outward and stays balanced; it never
piles up on one side. Ships that waited offshore (`shipsWaiting`, up to 4 drawn) ride at anchor
with furled sails beyond the bay rocks, just outside the harbor mouth. At night buildings are
silhouettes one step above the cliff, with tiny gold panes (at most two per house).

## A-09 · Morning (brief §2b palette, §5 choreography)
- The brief §2b palette is used as specified: sky `#8C6A86 → #D98B93 → #F7A07E → #FFC58F →
  #FFE29A`, sun `#FFF3C4` with halo `#FFD36E`, sea `#F2A98A / #C9786F / #8A5568`, cliff
  `#5A3B4A`. The tower is cream `#FFF1DE` with `#D9574A` bands.
- `reveal` runs the whole morning:
  - 0–0.35: the sky warms from the dawn palette and the sun clears the sea. The lamp, still
    burning at first light, goes out.
  - 0.35–0.65: the ship ties up (clear, glance), is still gliding in (late), or rides at
    anchor offshore (waited).
  - 0.65–0.9: the keeper dozes, stands, stretches and waves.
  - 0.8–1: new pieces rise 5 units into place and fade in. There is no confetti.
- `MorningSceneView` is `Animatable` on `reveal`, so a single `withAnimation` plays the stages
  in order instead of tweening every element at once.
- The keeper never speaks, after Lost in Play. He is drawn a little larger than life (about
  13 units against the 100-unit tower) so his four poses read at phone size. His knitted cap
  is his one spot of colour.
- Portrait (393×852): the horizon sits at the middle and the lower half is flat sea bands, so
  the "While you slept" card has a calm field.

## A-10 · Day, dusk and dawn (dioramas)
- **Day:** a hazy summer afternoon. The sky runs from sea-glass `#A9CFD3` to warm cream
  `#F5EBD4`, the sea is muted teal, the cliff warm sandstone `#A47C66` with a sage turf line,
  and the tower cream with red bands. Sage is the one cool note (brief §2c); the day sea and
  sky are kept soft so they read as calm, not cold. Two clouds at most.
- **Dusk:** the hour the lamp is lit. The sky runs from plum `#2E2546` to apricot `#F2A27C`,
  the beam is visible and the first stars are out.
- **Dawn:** cooler and paler than dusk, from `#34365C` to `#F8C8A2`, with the lamp still
  burning.
- **Night:** the ember ramp above, so a widget at night matches StandBy.
- The diorama framing fits x −76 ± 182 by y −145…+90 and keeps the lighthouse right of centre
  on wide frames. It works from the 158 pt small widget to full-width headers.
- **`DioramaConfiguration.lamp == nil` means the lamp hasn't been lit (yet).** The lantern is
  then glass that reflects the sky, with no halo and no beam. At dusk that unlit lantern is the
  widget's quiet invitation to light it; a level means it is burning. The surfaces pass should
  pass the live lamp level during a night and nil otherwise.

## A-11 · Lighthouse glyph
The tower, gallery, lantern and roof are one shape in a unit square, fitted to the frame. It
uses only the foreground-style hierarchy (`.primary` / `.secondary`), so the system can tint it.
- **Lit:** a solid lantern and two light wedges. They give a wide, centred mass that fills a
  28 pt circle.
- **Dim:** short, `.secondary` rays.
- **Dark:** a hollow lantern made by subtracting the shape (even-odd fill knocked out the
  overlaps), no rays, and the whole mark in `.secondary`.
Lit and dark differ in shape, so the difference survives tinting and red mode.

## A-12 · App icon
The lighthouse at dusk, lamp just lit, with the beam reaching across the sea and a dozen faint
stars. It uses a simplified headland (no quay, harbor or town) so it reads at 29 pt. The sky
runs from indigo-plum to apricot. It is rendered full-bleed and opaque at 1024×1024
(`hasAlpha: no`), with no rounded corners.

## A-13 · Accessibility
Each painting is one accessibility element with a short description ("The lighthouse at night,
its lamp burning steady"). The night clock and caption stay separate, readable text. The app's
full-screen night passes its safe area as `sceneTypeInsets`, so in landscape the type starts
past the Dynamic Island or notch instead of under it (the painting still fills the screen);
StandBy, the Lock Screen and widgets pass nothing and keep their layout. Motion
respects Reduce Motion.

## Device checks this pass adds (Stage 2 / coordinator)
- `.still` motion on the Lock Screen: the running-light glide, the berth `appears(at:)` and the
  dawn glow. The renderer can't show timer views on macOS.
- The live caption's `.relative` style inside the Live Activity.
- Red night mode on a real display: the steps were chosen from the simulated filter.

---

# Review pass (design critique of Simulator screenshots)

An award-level critique of the running app found the art strong on the Lock Screen and weak
where it is shown full screen. Each change below names the problem it answers. The audit still
passes everywhere; the Lock Screen and StandBy numbers did not move.

## A-14 · The town's lights sit a step below the lamp
At the town stage some thirty panes, street lamps and pier lamps all used lamp gold `#FFC857`
(grey 203), and the harbor beacon `#B8EBA8` was grey 219, brighter than the gold and close to the
caption's 231. Brief §2a keeps the brightest step for light, and the lamp is *the* light.
- Night windows are `#CE9A5A` (grey 160). The critique proposed `#C99455`, but that is grey 155
  and measures 1.27:1 against the walls after the red filter, under the audit's 1.3 floor;
  `#CE9A5A` measures 1.33:1 and still sits 43 grey steps below the gold.
- The beacon is `#6FA868` (grey 151): a navigation light at about a pane's value, not a second lamp.
- Its little tower is a dark silhouette at night (`.rock`), like the hulls. With the lighthouse's
  own `.tower` colour (grey 174) the dimmer green lens read *darker* than its housing in red mode;
  in `.stone` the housing vanished into the sea. Against the sea, the dark post makes the green
  light read above it, and the lighthouse stays the only lit tower.
- The inn's lamp, the lanes and the pier lamps glow in `.window` instead of `.lampGlow`, and the
  town's glows (`GlowLayer.townAtNight`) run at 0.6. `lampCore`/`lampGlow` belong to the lantern.
- Tonight's ship keeps the lamp's gold for its running light: it is the Lock Screen's one moving
  light (`TimerGlide` paints it in `lampGlow`), and a duller core inside a gold halo read as a hole.
- Dusk and dawn keep gold panes: the lamp is not lit yet at dusk, and the lit windows are the
  invitation.
Renders checked: `night-standby-24` in colour and red, `night-lock-24`, `voyage-*`.

## A-15 · Star size follows the view's shorter side
Stars were sized by the view's height (`h/160 × 0.62`), right for the 160 pt band and StandBy's
2×, but full screen (852 pt) that made 4–8 pt pink discs: petals, not stars. The radius now
follows the shorter side, which is the band's height on the Lock Screen and in StandBy and the
width on a tall screen, so portrait stars are 1–2 pt. A flat 1.4 pt cap (the critique's
suggestion) also shrank StandBy's stars and the app icon's, which is drawn at 1024 pt; this
rule leaves both exactly as they were. Night stars are a quieter `#E8D4C8` (less pink).

## A-16 · The home screen gets a portrait framing
Full-bleed portrait (393×852) used the widgets' framing: the world was a band in the upper middle
and 43% of the screen below it was flat sea, a grey slab at night with the lamp control floating
on it.
- `SceneCamera.diorama` has a portrait branch (aspect < 0.8). Only the home screen is that tall;
  every widget (158–338 pt) and the world view (≈393×426) keep their framings (their day
  renders are byte-for-byte unchanged).
- The world spans the width from the breakwater light (x −254) to the windmill's sails (+104):
  `scale = w/358`. The critique's `w/330` keeps the existing "lighthouse right of centre" clamp,
  which leaves x −220…+110 in view and cuts the beacon (x −249) and the schooner (−216) off the
  left edge; the gain in size was 8%, not worth losing a piece of the harbor.
- The horizon sits at 64%: the lamp lands near the middle (49%), the harbor at 67–73%, and only
  near water lies under the lamp control. The sky above is the header's.
- At night and dusk the diorama's near water dissolves into black, with the night painting's
  vignette (30% band in tall frames, 16% in wide ones). On widgets that fade starts below the
  breakwater and reads as the same painting StandBy shows. Day and dawn are unchanged.
Checked with a portrait probe (home chrome mocked over the diorama) at every sky and stage
1/9/24: the windmill and the beacon both stay in frame.

## A-17 · Where the lantern is, for the app
`WorldDioramaView.lampPoint(in:)` returns the painted lantern's point for a size, through the
diorama camera. The home screen starts the ignition beam there (X-28).

## A-18 · A morning close-up, worked out by the art
`MorningSceneView.closeUp(_:in:)` returns the zoom and anchor the app applies while the scene plays
alone (X-29). The portrait camera leaves the lower half for the card, so the keeper was 14 pt.
The close-up fits a subject in world units, chosen by the night:
- always the tower, finial to foot, with the keeper on the gallery;
- clear night or brief glance: the berth, where the ship ties up (the sun rises inside it);
- late arrival: the ship still out on the water at the end of the reveal (x ≈ −248);
- waited offshore: the ship at anchor beyond the rocks (x ≈ −274);
- this morning's new pieces, from the bounds of their painted marks.
It takes the largest zoom up to 1.7× (stepping down by 0.02) whose anchor keeps that subject
inside the margins (4% at the sides, clear of the Dynamic Island at the top) and keeps the
painting covering the screen (anchor within the view), centring the subject at 45% height.
At 393×852: a docked ship gets 1.66× about (0.553, 0.409), close to the critique's (0.55, 0.42);
the tower is ~175 pt and the keeper ~23 pt. A late ship gets 1.24×. A garden on the plateau
gets 1.42×, so its entrance (reveal 0.8–1) happens on screen. A ship waiting offshore already
sits at the left edge, so that morning gets no zoom: a fixed anchor would have cropped her, and
the critique's anchor would also have cropped every village and town piece east of x ≈ +22.
Landscape returns 1×: it already draws the tower ~150 pt tall beside the card.

## A-19 · The Lock Screen says "The Marigold reached port"
The activity only ends when the app runs, so at wake-up the caption still counted "Lamp lit
8h 40m" beside a ship at her berth. `NightSceneConfiguration.shipName` (optional, default nil, so
widgets and the in-app night are unchanged) turns that caption into a pair in `.still`: "Lamp
lit …" `disappears(at:)` the voyage's end and "The Marigold reached port" `appears(at:)` it, the
same moment the ship `appears(at:)` the berth. Only the LivingPainting primitives are used.
- `disappears(at:)` erases with a full-size colour, which takes all the space offered; around a
  line of text that pushed the caption down the band. Both lines are laid out once, hidden, and
  the timed pair is drawn in an overlay of that line-sized box.
- One line at the caption size. The longest name, "The Saltwater Rose reached port", is ~210 pt
  in the 217 pt type column of the 160 pt band; `minimumScaleFactor(0.7)` is the net for larger
  text. Its last word runs onto the faint top edge of the beam; it stays legible in colour and
  red.
- Snapshots and the app pick the line by date, so the renderer and the gallery show it too.

## Device checks this pass adds
- The caption swap on the Lock Screen and in StandBy at the voyage's end (timer views; the
  renderer can't run them). Also that six more timer views per painting stay within the archive.
- Red night mode: the dimmer windows and the beacon on its dark post.
