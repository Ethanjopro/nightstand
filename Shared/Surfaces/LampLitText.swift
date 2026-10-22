import SwiftUI

/// "Lamp lit 3h 12m", counting up by itself.
///
/// Built on iOS 18's `TimeDataSource`, so the system keeps it current in a Live Activity or
/// widget with no updates from the app. `.dateRange(startingAt:)` is the date the lamp was lit
/// up to *now*; `Date.ComponentsFormatStyle` renders that span as hours and minutes.
///
/// Why not `.durationOffset(to:)` with `Duration.UnitsFormatStyle`? That counts toward a
/// date, so for a date in the past it is negative and the style prints "-3h 12m" (checked on
/// macOS: there is no way to take the absolute value of a `TimeDataSource`). The date-range
/// source is already positive. Both styles are Foundation types, so the system renderer can
/// decode them (DECISIONS D-02: app-defined format styles blank the view).
struct LampLitText: View {
    var litAt: Date

    /// "3h 12m", or "12m" in the first hour. Seconds are never shown, so the text changes at most once a minute.
    static let span = Date.ComponentsFormatStyle(style: .narrow, fields: [.hour, .minute])

    var body: some View {
        Text("Lamp lit \(.dateRange(startingAt: litAt), format: Self.span)")
            .monospacedDigit()
    }
}

/// Just the span ("3h 12m"), for places that label it separately.
struct LampLitSpan: View {
    var litAt: Date

    var body: some View {
        Text(.dateRange(startingAt: litAt), format: LampLitText.span)
            .monospacedDigit()
    }
}
