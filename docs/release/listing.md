# App Store listing (draft)

Character limits are App Store Connect's. Check every field in App Store Connect before submitting.

## Name (30) and subtitle (30)
"Nightstand" may already be taken; App Store Connect says so when you create the app record.
Candidates, best first:
- **Nightstand: Lighthouse Clock**: subtitle "Keep the lamp lit all night"
- **Nightstand — Phone-Free Nights**: subtitle "A lighthouse by your bed"
- **Lamplight Nightstand**: subtitle "A bedside clock that's a game"

The home-screen name stays "Nightstand" (`CFBundleDisplayName`) whatever the store name is.

## Promotional text (170)
Put your phone down and the lamp keeps watch. Every phone-free night guides a ship home, and good
nights grow a little world on the cliff.

## Description
Nightstand is a bedside clock that's secretly a game about putting your phone down.

At bedtime, light the lamp and set your phone on its charger. In StandBy, your iPhone becomes the
lighthouse: the time glowing in the sky, the lamp's beam on the water, and a ship making its way to
port across the night. Leave the phone be and the lamp burns steady till morning.

In the morning, see what the light did while you slept. Ships come home, a harbor grows, and in
time a small town gathers on the cliff.

Gentle, never punishing:
• A quick glance is fine. The lamp flickers, and the ship stays on time.
• Longer use dims the lamp, and the ship comes in a little late. It is never lost.
• Nothing you've built is ever taken away.
• Only your own bedtime-to-wake window counts, so sleeping in never wins and a late night is no
  crime.

Made for StandBy, with a Live Activity that keeps the time and the voyage going all night with no
app running. Works in the app too, anywhere, without a stand. Red night mode for a dark bedroom.
Widgets for the Home Screen and StandBy, a Shortcut and a Control Center button to light the lamp.

Private by design: no accounts, no ads, no tracking. Screen Time tells Nightstand only when your
chosen apps pass a threshold; it never sees which apps you used, and nothing leaves your iPhone.

Free, with nothing to unlock. If it helps your nights, you can leave the keeper a tip.

## Keywords (100)
standby,bedside,clock,sleep,phone free,screen time,lighthouse,cozy,bedtime,habit,wind down

## Categories
Primary **Lifestyle**, secondary **Health & Fitness** (your call: it's a habit tool first and a
game second).

## Age rating
4+: no objectionable content, no web access, no user-generated content.

## App Privacy
"Data Not Collected." The tips are Apple's In-App Purchase; that is not collection by the developer.

## Screenshots
`scripts/app-store-screenshots.sh` writes them to `build/appstore/` at 6.9″ (the only size App Store
Connect requires): StandBy in colour, Home, the morning, the world, setting up StandBy, the in-app
night, StandBy in red night mode.

## In-App Purchases (consumable)
| Product ID | Reference name | Display name | Price |
|---|---|---|---|
| com.ethanjones.nightstand.tip.small | Tip (small) | A cup of tea | $0.99 |
| com.ethanjones.nightstand.tip.medium | Tip (medium) | A can of lamp oil | $2.99 |
| com.ethanjones.nightstand.tip.large | Tip (large) | A fresh coat of paint | $6.99 |

Each needs a review screenshot: the Support the keeper sheet, run from Xcode (local StoreKit).

## Review notes
Nightstand rewards phone-free nights. It uses the Screen Time API (FamilyControls with individual
authorization, and a DeviceActivity monitor) only to learn when the user's total use of apps they
chose passes 1, 5 and 15 minutes during their own sleep window. It never reads which apps were used.

A night normally lasts 8 hours. To see a whole night quickly: Settings → Advanced → turn on "Show
debug menu" → Debug → "Fast-forward a night" (a whole night in 8 minutes), or "Rehearsal night"
(30 minutes, with real Screen Time). The debug tools appear in TestFlight and review builds only.

StandBy shows the Live Activity when the phone is charging, locked and on its side; tap the small
lamp once to fill the screen.
