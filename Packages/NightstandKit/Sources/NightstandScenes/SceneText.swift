import SwiftUI
import NightstandCore

/// The clock digits. `.live` self-updates in widgets and Live Activities (iOS 18 `TimeDataSource`).
public struct SceneClockText: View {
    public var clock: SceneClock
    public init(_ clock: SceneClock) { self.clock = clock }

    /// "1:02" / "10:36" in 12-hour locales, "01:02" / "13:02" in 24-hour ones — bedside-clock style,
    /// no AM/PM. (`.hour(.defaultDigits(amPM: .omitted))` pads US English to "01:02".) A Foundation
    /// verbatim style, so the system renderer can decode it in widgets and Live Activities (D-02).
    public static var format: Date.VerbatimFormatStyle {
        let locale = Locale.current
        let uses12Hour = (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "").contains("a")
        let pattern: Date.FormatString = uses12Hour
            ? "\(hour: .defaultDigits(clock: .twelveHour, hourCycle: .oneBased)):\(minute: .twoDigits)"
            : "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)"
        return Date.VerbatimFormatStyle(format: pattern, locale: locale, timeZone: .current, calendar: .current)
    }

    public var body: some View {
        switch clock {
        case .live: Text(.currentDate, format: Self.format).monospacedDigit()
        case .fixed(let date): Text(date, format: Self.format).monospacedDigit()
        case .hidden: EmptyView()
        }
    }
}

/// The caption under the clock. `.litSince` counts up on its own.
public struct SceneCaptionText: View {
    public var caption: SceneCaption
    public var at: Date?
    public init(_ caption: SceneCaption, at: Date? = nil) {
        self.caption = caption
        self.at = at
    }

    public var body: some View {
        switch caption {
        case .text(let s):
            Text(s)
        case .litSince(let date):
            if let at {
                Text("Lamp lit \(Self.duration(at.timeIntervalSince(date)))")
            } else {
                // Live, maintained by the system: "Lamp lit 3h 12m". An iOS 18 TimeDataSource date
                // range with a Foundation format style changes once a minute, where a timer
                // ("3:12:05") would tick every second all night and show dashes on Always-On.
                Text("Lamp lit \(.dateRange(startingAt: date), format: Self.span)")
                    .monospacedDigit()
            }
        }
    }

    /// "3h 12m" — the live caption's format (system-decodable; no app-defined styles, D-02).
    static let span = Date.ComponentsFormatStyle(style: .narrow, fields: [.hour, .minute])

    /// "3h 12m"
    public static func duration(_ seconds: TimeInterval) -> String {
        let m = max(0, Int(seconds / 60))
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }
}
