# Nightstand Stage 1 Design Brief

Core idea: a quiet living painting where the lamp is the only warm, bright thing. Every reference below succeeds by taking things out. Hex values, timings and sizes marked (rec) are my recommendations. Everything else is sourced, and numbers in brackets point to the Sources list.

## 1. Art direction (code-drawn scenes)
- **Hand-drawn comes from imperfect geometry, not texture.**
  - Apple's words: Old Man's Journey [ADA 2017 winner] has a "hand-drawn art style" and "exceptionally crafted landscapes" [15]. Gibbon: Beyond the Trees [ADA 2022 Social Impact winner] has "gorgeous hand-drawn landscapes" [3]. grug [ADA 2026 Delight and Fun winner] is praised for a "scribbled design" and "clever simplicity" [5].
  - (rec) Build every shape as a `Path` with seeded per-vertex jitter of about ±0.6% of width. Use a fixed seed so nothing shimmers between frames.
  - (rec) Bow the tower sides, make stripe widths uneven, and use round line caps.
  - (rec) Use one stroke weight, about 1.5% of scene height, for small details only. Large masses get no outline.
- **Use five layers at most, each a single flat fill:** sky, far headland, sea bands, cliff plus tower, foreground rock. Separate layers by value step, not by line.
  - [Alto's Odyssey, ADA 2018 winner]: Zen Mode removed goals, points and fail states, and the team's stated lesson was "taking things out" [14].
- **Pass the silhouette test.** The lighthouse must read as one solid shape at 60pt tall.
  - [Monument Valley, ADA 2014 winner, per Wikipedia, not Apple's page] aimed for frames "worthy of public display", drew on Japanese prints, and used color as a guide [16].
  - (rec) Reserve lamp gold for light sources only.
- **Gradients appear only in the sky (2-3 stops) and the beam (alpha falloff).** Everything else is flat.
- **Leave out:**
  - window detail beyond two lit panes
  - more than two cloud shapes
  - particles at night
  - any text baked into the art
  - dialogue and speech bubbles
- [Lost in Play, ADA 2024 Innovation winner]: the characters act without speech [9]. The keeper stretches awake in about 4 poses and says nothing.

## 2. Palettes
**(a) Night: luminance first.**
- StandBy low-light renders widgets in the vibrant mode with a red tint [11]. Live Activities receive the tint automatically [12]. The system replaces your hues, so only luminance survives. Author the scene as a 7-step ramp and test it with a grayscale filter.
- The hex values below are the in-app, full-color render. Contrast is measured against black.

| Step | Hex | Contrast vs black | Use |
|---|---|---|---|
| N0 | #000000 | 1.0 | void, sky |
| N1 | #2B0606 | 1.13 | atmosphere only; will vanish under reduced luminance |
| N2 | #560C09 | 1.45 | sea, far headland |
| N3 | #85150F | 2.11 | cliff |
| N4 | #B52219 | 3.21 | tower, wave crests |
| N5 | #E0352A | 4.71 | status text, beam core |
| N6 | #FF5240 | 6.53 | clock digits, lamp flare (at most 2% of pixels) |

- Adjacent shapes that must read need at least 1.3:1 between them. Clock and status text need at least 4.5:1 [13].
- Pure-red-channel reference: #790000 is about 1.8:1, #B70000 about 3:1, and #EB0000 about 4.5:1.

**(b) Sunrise (rec).**
- Precedent: Tide Guide [ADA 2026 Visuals and Graphics winner] has a palette "designed to match the color of the sky throughout the day" [5].
- Sky, top to horizon: #8C6A86, #D98B93, #F7A07E, #FFC58F, #FFE29A.
- Sun: core #FFF3C4 with halo #FFD36E.
- Sea, top to bottom: #F2A98A, #C9786F, #8A5568.
- Cliff silhouette: #5A3B4A.
- Card: cream #FFF6EA with ink #3F2630, which is 12.8:1.
  - Ink on the lightest sky step is 10.8:1.
  - Ink on the dusky top band is only 2.95:1, so put no dark text there. Cream on that band is 4.3:1.

**(c) Accents (rec).** Keep to six hues or fewer.
- Lamp gold #FFC857, for light only.
- Tower stripe #D9574A on #FFF1DE.
- Ship hull #7A3E3A with a cream sail.
- Harbor timber #B07A4F.
- Town roofs terracotta #C8553D and ochre #E0A458.
- Sage #8FA98B, as the only cool note.

## 3. Typography (system fonts)
- HIG: avoid Ultralight, Thin and Light weights [13]. Live Activities need "medium weight or higher" [10].
- **Clock:** SF Rounded Medium with `.monospacedDigit()` so the digits don't jitter (rec).
  - About 76pt in the Live Activity band, since the band is at most 160pt tall.
  - The status line "Lamp lit 3h 12m" is SF Rounded Medium at 16pt or larger.
- **Morning heading:** "While you slept" in New York Semibold, 30pt (rec).
- **Story lines:** New York Regular, 20pt, with loose leading (rec). HIG says loose leading helps longer passages [13].
- **Meta labels:** SF Rounded Medium, 13pt (rec).
- SF Mono for the debug menu only. Use text styles in the app so Dynamic Type works.

## 4. Live Activity and StandBy
- **Flag for builders.**
  - HIG: in StandBy the Live Activity shows its **minimal** presentation. Tapping it opens the Lock Screen presentation scaled 2x [10].
  - The spec assumes a full painting all night. Don't assume this; verify in the Simulator and on a device which presentation StandBy shows by default.
  - Design both:
    - **Minimal:** a lit-lamp glyph that works inside a 28pt circle [10].
    - **Full scene:** the Lock Screen presentation, about 371-408 × 84-160pt, which is 742-816 × 168-320pt at 2x [10][12].
- **Background and edges.**
  - Use a pure-black activity background. The system extends it to fill the screen, so the sky becomes the bezel.
  - Art that runs to the edges gets cut off [12]. Fade the sea to black and contain the scene in a shape.
  - Use 14pt margins [10][12] and high-resolution assets for the 2x scale.
  - Don't copy notification layouts [10].
- **Motion.** Animations are capped at 2s, and the system plays none on a reduced-luminance Always-On display [10]. The night scene is therefore a still painting.
  - Drive the ship from `ProgressView(timerInterval:)`.
  - Use discrete beam states (full, short, dark) instead of animated flicker.
- **Lifetime.**
  - Live Activities are meant for events of 8 hours or less [10].
  - End the activity at wake time and set a 15-30 minute dismissal so the "arrived" scene lingers [10].
- **Flighty lessons** [ADA 2023 Interaction winner]:
  - a simple circular progress element
  - one line per item, in the manner of a departure board
  - a minimal state that doesn't depend on live updates
  - updating only when content changes [6][10]
  - Show three things only: time, ship progress, lamp state.
- **Other rules.**
  - Never use an alert overnight, because alerts light up the screen [10].
  - Verify a self-updating time-of-day `Text` inside a Live Activity. `.time` style may not tick, and the HIG says to let the system refresh times [11].
  - Only always-on iPhones stay lit. The scene must still read with just the lamp and clock visible.

## 5. Motion, sound and haptics
- HIG: motion should be purposeful, brief and cancelable. Haptics should be short, matched to the animation, and optional [13].
- Pine Hearts [ADA 2026 Inclusivity winner] offers settings that ease motion and sensory feedback before play begins [5]. Put Reduce Motion, Sound and Haptics toggles in onboarding.
- **Light the lamp** (rec), modeled on the (Not Boring) Habits checkbox [ADA 2022 Delight and Fun winner]. That checkbox combines animation, custom sound and haptics tuned over "thousands of iterations", and it needs a hold to trigger [8].
  - Press and hold for about 0.9s, with a soft rising Core Haptics ramp.
  - One transient tap at ignition.
  - The lamp fades up over 1.2s with easeOut.
  - A single beam sweep takes 2s.
  - One warm bell note, 600ms or less, with no melody. The UI fades to black after 3s.
- **Morning reveal** (rec), 3.5s total:
  - Sky warms over 1.8s with easeInOut.
  - Sun rises over 2.2s.
  - Ship docks with a critically damped spring and no overshoot.
  - Card rises after a 0.4s delay, and its lines stagger 0.25s apart.
  - Two soft haptics: one at sunrise, one when the card lands.
  - Sound is a pad swell of 4s or less. Alto's Odyssey [ADA 2018] used a score with no standard time signature, so the music never sounds predictable [14].
- **World piece unlock** (rec): the piece strokes on over 0.6s, then fills in 0.4s. One soft haptic. No confetti, at most one celebration per morning, dismissible by tap.
- The night itself is silent.

## 6. Gentle game design
- Gentler Streak [ADA 2024 Social Impact winner] has an "optimistic and encouraging" tone. Its messaging counts a short, modest effort as a good day, and its Monthly Summary compares you to your own history [2][7]. Apple's piece does not describe missed-day mechanics, so none are claimed here.
- Finch [App Store Editors' Choice badge, from its listing] [18]. It is reported by a third-party review, not by Finch, to never scold a missed day and to reward the pet thriving rather than a streak counter [18].
- Alto's Odyssey Zen Mode [14] and Sago Mini Jinja's Garden [ADA 2026 Interaction winner, "no timer, no to-do lists"] [5] both remove failure and pressure.
- **Rules (rec):**
  - Drive world growth from total good nights, not consecutive ones, so a miss only pauses it.
  - A bad night delays the ship, and a late ship still counts as a night tended.
  - On a reset, say "A new run begins." Show "best run" beside the current count.
  - Never show an empty slot, a lock or a countdown to the next piece.
- **Cadence (rec).** (Not Boring) Habits uses a 66-level progression with named milestones [8].
  - A new visible element every 3 good nights for the first two weeks.
  - Then one every 7 nights.
  - Each stage (ships, harbor, town) has about 4 pieces.
- **Copy examples:**
  1. "The lamp burned all night."
  2. "A restless night. The ship will be along."
  3. "You glanced once. The lamp flickered, then steadied."
  4. "The ship docked at ten. Late, but safe."
  5. "7 nights in a row. The harbor is getting busy."
  6. "A new run begins. The harbor is still yours."
  7. "Nothing was lost."
  8. "Goodnight. I'll keep watch."

## 7. Onboarding
- HIG: onboarding should be fast and optional, teach through interactivity, and defer nonessential setup. A permission request belongs in onboarding when it shows the reason and the benefit [13].
- Opal [ADA 2025 Social Impact finalist] is an ADA-recognized app about spending less time on devices, praised for "easy-to-set-up customizations" [4]. It is the closest precedent for the Screen Time prompt.
- **Flow (rec), 4 screens at most:**
  1. The lamp lights itself, with no text.
  2. Bedtime and wake time with defaults (11pm, 7am).
  3. A mock of the phone on its side on a charger.
  4. A Screen Time priming screen before the system sheet: "Nightstand counts minutes, never what you do." It includes a "Skip, use in-app mode" option.

## 8. Do / Don't
**Do:**
- Reserve the brightest step and lamp gold for light.
- Test the scene in grayscale.
- Keep the night scene still.
- Give every miss a warm sentence.

**Don't:**
- Rely on hue or thin type at night.
- Run art to the Live Activity edges.
- Use alerts, streak-loss warnings or locked slots.
- Add confetti.

*Dropped as unverifiable:* Forest, Townscaper and Alto's Adventure (no Apple recognition found).

## Sources
1. https://www.apple.com/newsroom/2023/06/apple-announces-winners-of-the-2023-apple-design-awards (Flighty, Interaction winner)
2. https://developer.apple.com/design/awards/2024/
3. https://developer.apple.com/design/awards/2022/
4. https://developer.apple.com/design/awards/2025/
5. https://developer.apple.com/design/awards/ (2026)
6. https://developer.apple.com/news/?id=970ncww4 (Flighty)
7. https://developer.apple.com/news/?id=3m0ht22s (Gentler Streak)
8. https://developer.apple.com/news/?id=9ab1g4r3 ((Not Boring) Habits)
9. https://developer.apple.com/news/?id=n4w6zydm (Lost in Play)
10. https://developer.apple.com/design/human-interface-guidelines/live-activities
11. https://developer.apple.com/design/human-interface-guidelines/widgets
12. https://developer.apple.com/videos/play/wwdc2023/10194/
13. HIG: https://developer.apple.com/design/human-interface-guidelines/ (typography, motion, playing-haptics, accessibility, onboarding)
14. https://en.wikipedia.org/wiki/Alto%27s_Odyssey (ADA June 4, 2018); http://thenextweb.com/news/how-altos-odyssey-transports-players-to-a-whole-new-world
15. https://itsnicethat.com/news/apple-design-awards-2017-winners-080617
16. https://en.wikipedia.org/wiki/Monument_Valley_(video_game)
17. https://www.apple.com/newsroom/2019/12/apple-celebrates-the-best-apps-and-games-of-2019/ (Sky: Children of the Light, iPhone Game of the Year 2019; cited in this brief only for this award, with no design lesson drawn from it)
18. https://apps.apple.com/app/id1528595748 (Finch, Editors' Choice); https://www.alphonsolabs.com/best-habit-tracker-apps-adhd-2026/amp/ (reported behavior, not official)