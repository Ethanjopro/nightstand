import SwiftUI
import NightstandCore

/// The clock digits. `.live` self-updates in widgets and Live Activities (iOS 18 `TimeDataSource`).
public struct SceneClockText: View {
    public var clock: SceneClock
    public init(_ clock: SceneClock) { self.clock = clock }

    static let format = Date.FormatStyle.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()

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
                // Live, maintained by the system: "Lamp lit 3 hr, 12 min". The relative style
                // moves once a minute after the first hour, where a timer ("3:12:05") would tick
                // every second all night and show dashes on the Always-On display.
                Text("Lamp lit \(Text(date, style: .relative))")
                    .monospacedDigit()
            }
        }
    }

    /// "3h 12m"
    public static func duration(_ seconds: TimeInterval) -> String {
        let m = max(0, Int(seconds / 60))
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }
}
