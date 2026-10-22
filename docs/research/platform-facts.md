# Nightstand iOS platform research (Xcode 26.3, SDK 26.2, simulator iOS 26.3)

Tags: [Apple] official doc or SDK. [DTS] Apple engineer on the developer forums. [Forum] developer post. [Tested] verified on this Mac in scratch projects at `/private/tmp/claude-501/-Users-ethanjones-Documents-Claude-Projects-Nightstand/130415f3-e65c-45d4-8d5a-5c9f6749770e/scratchpad/spike` and `.../scratchpad/xg`.

**Headline findings**
1. iOS 18+ has a true live wall clock: `Text(.currentDate, format: .dateTime.hour().minute())` [Tested]. iOS 17 has none.
2. `fractionCompleted` is nil for `ProgressView(timerInterval:)`, but `.mask` and `.rotationEffect` still animate [Tested].
3. The DeviceActivityMonitor extension cannot practically update a Live Activity. Lamp state catches up on the next app run.
4. Put intents in source folders compiled into both the app and widget targets. Do not rely on the package route.
5. StandBy shows a Live Activity as the minimal view first. It fills the screen only after a tap (see Q5).

## Q1 Live wall-clock time
**Answer.** On iOS 18+, use `Text(.currentDate, format: .dateTime.hour().minute())`. It combines `TimeDataSource<Date>.currentDate` with any `DiscreteFormatStyle`. `Date.FormatStyle` conforms since iOS 18 (SDK swiftinterface).
- [Tested] It type-checks only under iOS 18 availability.
- [Tested] In a Live Activity on the iOS 26.3 Lock Screen it advanced 11:27, 11:28, 11:29 PM with no re-render (the render timestamp did not change).
- It is locale-aware (12h/24h) and safe across midnight.
- `.hour(.defaultDigits(amPM: .omitted))` type-checks. Seconds are untested.
- Apple's `SystemFormatStyle` (DateOffset, DateReference, Stopwatch, Timer) is elapsed or relative only. `Text(date, style: .time)` is static.

**iOS 17 trick** `Text(startOfDay, style: .timer)`: no source documents it.
- [Tested] On 26.3 it renders as words ("23 hours, 27 minutes"), not 23:27:15, so it is useless as a clock.
- From API facts: it is 24h only. The anchor is fixed, so it reads "24 hours..." after midnight until re-anchored, and a sleeping app cannot re-anchor it.
- Forum 745814 says timer seconds show as dashes under always-on.

**Clock apps before iOS 18:** Apple said there was no current-time text. Apps used per-minute timeline entries, which are budget-limited [Forum 650293].

**Min iOS:** 18.0 (gate with `#available`). On 17, omit the wall clock and show "Lamp lit" elapsed via `.timer` from the lamp-lit date.
**Confidence:** high for 18+, medium for the 17 fallback.
Sources: https://developer.apple.com/documentation/swiftui/timedatasource , https://developer.apple.com/documentation/swiftui/systemformatstyle , https://developer.apple.com/forums/thread/763273 , https://developer.apple.com/forums/thread/745814 , https://developer.apple.com/forums/thread/650293

## Q2 LiveActivityIntent starting an activity from the background
**Answer.** Yes.
- [Apple] LiveActivityIntent (iOS 17.0): the system launches the app process without opening the app, and `perform()` may call `Activity.request`.
- WidgetKit doc: a LiveActivityIntent always runs in the app's process and must be in the app target. The widget needs the type too, to build `Button(intent:)`.
- [DTS] Triggers are an interactive widget button, Shortcuts and Siri. The user-initiated path grants the privilege.
- Plain local background starts (for example a location wake) throw `ActivityAuthorizationError.visibility`.
- Buttons are inactive on a locked device until unlock [Apple].
- A bedtime Shortcuts automation is unverified (Stage 2).
- iOS 26.0 adds `request(...style:alertConfiguration:start:)` to schedule a start date. It needs an alert configuration [SDK, WWDC26-223].

**Min iOS:** 17.0. **Confidence:** high on docs and DTS. It cannot be tested in the simulator.
Sources: https://developer.apple.com/documentation/appintents/liveactivityintent , https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities , https://developer.apple.com/forums/thread/818467

## Q3 Extensions updating a Live Activity
**Answer.** Effectively no.
- [Tested] ActivityKit's swiftinterface has no extension-unavailable annotations, so it compiles in an extension.
- Apple documents update and end only from the app (foreground or BackgroundTasks) or via push.
- [Forum 735382] From a widget-extension process `Activity.activities` was empty. It worked only once the intent ran in the app process.
- I found no evidence that the DeviceActivityMonitor can update an activity, and I did not test it.
- Plan: the monitor writes events to the App Group, and lamp state catches up on the next launch.
- Stage-2 probe: log `Activity<T>.activities.count` inside `eventDidReachThreshold`.

**Min iOS:** n/a. **Confidence:** medium-high (the negative result is not Apple-confirmed).
Sources: https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities , https://developer.apple.com/forums/thread/735382

## Q4 Lifetime, staleDate, ended behavior
**Answer.** [Apple, DTS] A Live Activity is active for up to 8h. The system then ends it and clears the Dynamic Island, and the Lock Screen copy stays up to 4h more (12h max).
- Dismissal: `.default` is 4h, `.after(date)` must fall within that window, or `.immediate`.
- A 22:30 to 07:00 night (8.5h) ends about 06:30, and the last render stays.
- [Tested, app-ended] After `Activity.end` the card stayed. `Text(.currentDate)` kept ticking (11:29 to 11:31) and `ProgressView(timerInterval:)` ran to 100%. A system end at 8h is untested; I infer it behaves the same.
- [Tested] I set `staleDate` to start+60s. At +94s, with the screen off and on, the view still showed `isStale == false` and was not re-rendered. A content update (`end`) re-rendered it with `isStale == true`.
- So the system does not re-render at `staleDate` by itself (simulator only). Do not rely on `isStale`; keep views date-driven.

**Min iOS:** 16.1/16.2. **Confidence:** high for 8+4, medium for stale and ended behavior (simulator).
Sources: https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities , https://developer.apple.com/forums/thread/797676 , https://developer.apple.com/documentation/activitykit/activitycontent/staledate

## Q5 StandBy presentation
**Answer.** [Apple] In StandBy a Live Activity first appears as the minimal presentation. Tapping it expands to fill the display, using the Lock Screen presentation scaled 2x. A custom `activityBackgroundTint` extends to the full screen. A default background blends with the bezel and scales slightly larger.

Environment values:
- `isActivityFullscreen` (iOS 16.1, back-deployed to 17) detects the full-screen presentation.
- `showsWidgetContainerBackground` is false in StandBy and true on the Lock Screen [WWDC26-223 summary, medium confidence].
- `isLuminanceReduced` is for Always-On, where the system does no animations.
- `activityFamily` (iOS 18) is `.medium` on iPhone. `.supplementalActivityFamilies([.small])` (iOS 18) is for Watch and CarPlay, not StandBy.

**Night mode:** the system applies a red tint automatically. There is no API to detect or override it, so check contrast [HIG, WWDC23-10194]. Users can disable it in Settings. `isLuminanceReduced` was reported unreliable on the Lock Screen [Forum 717669].

**HIG:** 14pt margins, keep graphics off the edges (they clip when scaled), animations at most 2s. A Lock Screen presentation over 160pt is truncated [Apple]. [Tested] An over-tall card had its top row clipped.

**Flags.** Full-screen appears only after a tap. Whether it persists through screen-off, or what a non-always-on phone shows overnight, is undocumented, and StandBy is not in the simulator. A Stage-2 device test decides the "living painting" assumption.
**Confidence:** high on mechanics, low on overnight persistence.
Sources: https://developer.apple.com/design/human-interface-guidelines/live-activities , https://developer.apple.com/documentation/swiftui/environmentvalues/isactivityfullscreen , https://developer.apple.com/videos/play/wwdc2023/10194/ , https://developer.apple.com/videos/play/wwdc2026/223/ , https://developer.apple.com/documentation/swiftui/environmentvalues/activityfamily

## Q6 ProgressView(timerInterval:) in Live Activities
**Answer.** [Apple] `fractionCompleted` is nil when progress is "relative to a date interval".
- [Tested] A custom `ProgressViewStyle` was applied but received `fractionCompleted == nil`, so a custom style cannot place a ship.
- [Tested] `.mask(Capsule()...)` and `.rotationEffect(.degrees(-90))` (with a frame) kept animating on the iOS 26.3 Lock Screen. The fill advanced across screenshots and ended at 3:00.
- `clipShape` is untested (expected to behave like `mask`).
- Also untested: using the ProgressView as a mask source for other art, and StandBy/always-on rendering. An old bug left it stuck at 100% in the Dynamic Island and always-on on iOS 16.2 (forum 722073).
- Limits [Forum 834337]: the bar height is fixed, the track is not stylable, and `scaleEffect` distorts the corners.
- The default view shows a system timer label with seconds dashed when dimmed ("1:--").

**Min iOS:** 16.2. **Confidence:** high for nil, mask and rotation on the 26.3 simulator; low for StandBy.
Sources: https://developer.apple.com/documentation/swiftui/progressviewstyleconfiguration/fractioncompleted , https://developer.apple.com/forums/thread/834337 , https://developer.apple.com/forums/thread/722073

## Q7 Screen Time (FamilyControls / DeviceActivity)
- **Memory:** the monitor extension is limited to 6 MB. This is forum-only; DTS acknowledged FB22279215 without changing it. Medium confidence.
- **Schedule limits:** minimum 15 min, maximum 1 week, and 20 monitored activities per app plus extensions [Apple SDK docs: `intervalTooShort`, `intervalTooLong`, `excessiveActivities`].
- **Overnight** (`intervalStart` after `intervalEnd`): I found no Apple or forum confirmation, so test on a device.
  - Use time-only components for both ends. Mixing date and time-only components fails silently [Forum 729841].
  - Fallback: two schedules (22:00 to 23:59:59, and 00:00 to wake) with distinct `DeviceActivityName`s. Thresholds then reset per interval.
- **Events:** the callback fires once the apps, categories and domains have been "in use longer than the event's threshold within the activity's scheduled interval" [Apple]. That is cumulative per interval.
  - Several named events (1, 5, 15 min) go in one `startMonitoring(events:)` dictionary.
  - `includesPastActivity` (iOS 17.4+) decides whether usage before `startMonitoring` counts toward the threshold.
  - Known bugs: duplicate or early callbacks on iOS 18.5 and 26 [Forum 786854, 840907]. Make handlers idempotent.
- **Auth:** `AuthorizationCenter.shared.requestAuthorization(for: .individual)` (iOS 16.0, async throws) prompts for Face ID or passcode. `FamilyActivitySelection` is Codable; persist its JSON in the App Group. Tokens are voided if authorization is revoked.
- **Simulator:** `FamilyActivityPicker` is empty, so Screen Time is device-only [Forum 732041, 759456].
- **Entitlement:** the Xcode capability sets `com.apple.developer.family-controls` for development. App Store and TestFlight need a distribution request at developer.apple.com/contact/request/family-controls-distribution [Apple]. Reported: each app and extension bundle ID needs its own approval [Forum].

**Confidence:** high for limits and API, medium for memory and entitlement details, low for overnight.
Sources: https://developer.apple.com/documentation/deviceactivity/deviceactivityevent/init(applications:categories:webdomains:threshold:includespastactivity:) , https://developer.apple.com/forums/thread/823431 , https://developer.apple.com/documentation/familycontrols/familyactivityselection , https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.family-controls , https://developer.apple.com/forums/thread/729841

## Q8 CoreMotion history
**Answer.** [Apple] `queryActivityStarting(from:to:to:withHandler:)` (iOS 7+) keeps at most the last 7 days. No samples gives `CMErrorUnknown`, and results can lag several minutes. [Tested] In the simulator `isActivityAvailable()` is false and the query returns CMErrorDomain code 104, so it is device only. The Info.plist key is `NSMotionUsageDescription`; it is standard but I did not re-verify it.
**Confidence:** high.
Source: https://developer.apple.com/documentation/coremotion/cmmotionactivitymanager/queryactivitystarting(from:to:to:withhandler:)

## Q9 XcodeGen
**Answer.** [Tested] XcodeGen 2.46.0 is the latest release. Synced folders arrived in 2.44.0, and `explicitFolders` and excludes in 2.45.0. Everything below worked:
- `syncedFolder` sources
- a local package
- a package test target in a scheme
- per-config entitlements
- a `Debug-Device` config

`xcodebuild test -scheme Nightstand` ran the package tests (TEST SUCCEEDED). The same synced folder listed under two targets also built.
```yaml
projectFormat: xcode16_0
configs: {Debug: debug, Debug-Device: debug, Release: release}
packages: {NightstandKit: {path: NightstandKit}}
targets:
  Nightstand:
    sources: [{path: App, type: syncedFolder}]
    dependencies: [{package: NightstandKit}]
    settings:
      configs:
        Debug:        {CODE_SIGN_ENTITLEMENTS: Config/Debug.entitlements}
        Debug-Device: {CODE_SIGN_ENTITLEMENTS: Config/Device.entitlements}
schemes:
  Nightstand:
    test: {config: Debug, targets: [{package: NightstandKit/NightstandKitTests}]}
```
Do not use the `entitlements:` key for per-config files, because it sets every config. Keep `.entitlements` files outside synced roots.
**Confidence:** high.
Sources: https://github.com/yonaskolb/XcodeGen/blob/master/Docs/ProjectSpec.md , https://github.com/yonaskolb/XcodeGen/releases

## Q10 App Intents in a local package
**Answer.** Sources disagree.
- [DTS 2024, thread 759160] You need `AppIntentsPackage` in both modules. Static SwiftPM libraries were not supported. The safe route is the same source file in the app and extension targets. The `AppShortcutsProvider` and its intents must be in the main app target.
- [Forum, Oct 2025] Xcode 26 auto-discovers intents in any package. `AppIntentsPackage` is only needed for AppEntity across packages.
- [Tested, Xcode 26.3, deployment 17.0] An intent in a local static-linked SPM package, with no `AppIntentsPackage`, was extracted into both the app's and the appex's `Metadata.appintents`. The same held for a shared synced folder compiled into both targets.
- Not tested: runtime `perform()` from the widget. Forum 775825 reports it never ran with widget code in a static library. Making the library dynamic fixed it, and Apple asked for a sysdiagnose.

**Recommendation:** keep intents (and any `AppShortcutsProvider`) as source in a shared folder compiled into the app and widget targets. Keep pure game logic in the package. Per the WidgetKit doc, a LiveActivityIntent must be in the app target.
**Min iOS:** 17.0 for `AppIntentsPackage`. **Confidence:** high for build and metadata, medium for runtime.
Sources: https://developer.apple.com/forums/thread/759160 , https://developer.apple.com/documentation/appintents/appintentspackage , https://developer.apple.com/forums/thread/775825

Draft saved at `/private/tmp/claude-501/-Users-ethanjones-Documents-Claude-Projects-Nightstand/130415f3-e65c-45d4-8d5a-5c9f6749770e/scratchpad/platform-research.md`.