import Foundation
import os

/// A tiny rolling text log in the App Group, written by the monitor extension and the app's
/// Screen Time detector. The extension runs unseen in the middle of the night with no debugger
/// attached, so this is how Stage 2 finds out what actually happened: did the schedule start at
/// bedtime, which thresholds fired, was anything ignored and why.
///
/// One line per event, newest last, capped so the file (and the extension's memory) stays small:
///     2026-10-22T03:14:05-05:00 [monitor] usage.5 8F2C.w recorded 300s
public enum MonitorLog {
    public static let fileName = "monitor-log.txt"
    public static let maximumLines = 120

    public static func url(in store: SharedStore = .shared) -> URL {
        store.directory.appendingPathComponent(fileName)
    }

    /// Appends one line. Never throws and never blocks the caller for long: losing a log line
    /// is always better than disturbing a threshold callback.
    public static func append(_ source: String, _ message: String, now: Date = Date(), store: SharedStore = .shared) {
        let stamp = ISO8601DateFormatter()
        stamp.timeZone = .current
        let line = "\(stamp.string(from: now)) [\(source)] \(message)"
        // Also to the unified log (Console.app, with the iPhone connected: filter by the subsystem),
        // for watching a threshold land live without opening the app.
        Logger(subsystem: "com.ethanjones.nightstand", category: "NightLog").info("\(line, privacy: .public)")
        let target = url(in: store)
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: target, options: [], error: &error) { url in
            var lines = (try? String(contentsOf: url, encoding: .utf8))?
                .split(separator: "\n", omittingEmptySubsequences: true).map(String.init) ?? []
            lines.append(line)
            if lines.count > maximumLines { lines.removeFirst(lines.count - maximumLines) }
            try? (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// The most recent lines, oldest first (for the debug menu).
    public static func recentLines(limit: Int = 40, store: SharedStore = .shared) -> [String] {
        var text: String?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url(in: store), options: [], error: &error) { url in
            text = try? String(contentsOf: url, encoding: .utf8)
        }
        let lines = text?.split(separator: "\n", omittingEmptySubsequences: true).map(String.init) ?? []
        return Array(lines.suffix(limit))
    }
}
