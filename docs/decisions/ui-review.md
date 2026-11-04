# UI review before release (2026-11-03)

Every screen was captured without taps (`scripts/showcase.sh`, DEBUG showcase launches on a
throwaway store) at extra-small, the default, AX3 and AX5 text sizes on an iPhone 17 Pro, plus the
surface gallery and the scene renders. Ranked by how visible each problem was. All are fixed.

| # | Where | Problem | Fix |
|---|---|---|---|
| 1 | Settings, onboarding "Your night" | At accessibility sizes the dial's "8 hours / your window" spilled out of its ring and the Bedtime / Wake cards clipped ("0:30 PM", "Wak up"). | The readout is capped at xxLarge inside its fixed ring (the pickers are the accessible way in); the two cards stack at accessibility sizes. |
| 2 | World | The hero faded from dark sea into cream through a muddy brown band (a linear blend of two far-apart colours). | The page now rises over the painting with the morning card's rounded edge and soft shadow: one clean line, the same language as "While you slept". |
| 3 | Home, Morning, in-app night, large widget | Portrait framings cut the windmill (and at Morning, half the village) at the right edge, which reads as a mistake rather than a crop. | `SceneCamera.villageEdge` (112) keeps the sails in frame with a little air; the lighthouse moves from 74–76% to ~70% across. Wide framings (Lock Screen, StandBy) are unchanged. |
| 4 | Morning card | "ships in the harbor" wrapped to two lines while the other two stats sat on one, breaking the row. | "in the harbor". One value, one short label, as the stats row was modelled on (Flighty, Apple Design Award 2023, Interaction). |
| 5 | Every sheet | Sheets don't inherit the app's text-size cap, so Settings grew past the layouts at AX5. | `DS.largestText` (AX3) is applied at the app root and on every sheet. |
| 6 | Home | "Bedtime 10:30 · Wake 6:30" truncated at large sizes; the 8-hour hint and the hold nudge stayed at fixed sizes. | The line wraps; every remaining fixed label uses `@ScaledMetric` like the rest of the app. |

Looked at and left alone: the welcome title over the lit lamp at AX sizes (legible on its scrim, and
the moment is the art); the tall empty sky on Home (deliberate: the header's room); the night
view's clock, which is designed at a fixed size and doesn't follow Dynamic Type. The tip sheet
shows "Tips aren't available right now" in showcase launches because StoreKit's local
configuration only applies when running from Xcode.
