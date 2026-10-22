import SwiftUI
import SwiftData
import NightstandCore

/// The keeper's log: a quiet logbook of every night the lamp was lit, newest first. Nights are filed
/// by the evening they began (so a night lit on 31 Oct and ended on 1 Nov stays in October). One line a night
/// with a lamp glyph for how it went; tap a page to read the whole morning story.
/// It records. It never grades: a night the ship waited offshore reads as warmly as any other.
struct KeepersLogView: View {

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \NightLogEntry.windowStart, order: .reverse) private var entries: [NightLogEntry]

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    emptyState
                } else {
                    logbook
                }
            }
            .background(DS.Shell.paper.ignoresSafeArea())
            .navigationTitle("Keeper's log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(DS.Shell.paper, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(DS.Shell.ui(.body, weight: .semibold))
                }
            }
            .navigationDestination(for: NightLogEntry.self) { LogPageView(entry: $0) }
        }
        .preferredColorScheme(.dark)
        .tint(DS.Shell.sage)
    }

    // MARK: Logbook

    private var logbook: some View {
        List {
            if let summary {
                Section {
                    Text(summary)
                        .font(DS.Shell.serif(.callout, weight: .regular))
                        .foregroundStyle(DS.Shell.secondary)
                        .listRowBackground(SwiftUI.Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            ForEach(months, id: \.title) { month in
                Section {
                    ForEach(month.entries) { entry in
                        NavigationLink(value: entry) { LogRow(entry: entry) }
                            .listRowBackground(SwiftUI.Color.clear)
                            .listRowSeparatorTint(DS.Shell.hairline)
                    }
                } header: {
                    Text(month.title)
                        .font(DS.Shell.ui(.subheadline, weight: .semibold))
                        .foregroundStyle(DS.Shell.secondary)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    /// "12 nights kept · best run 7": your own history, side by side (D-13).
    private var summary: String? {
        let progress = model.state.progress
        guard progress.nightsKept > 0 else { return nil }
        let kept = progress.nightsKept == 1 ? "1 night kept" : "\(progress.nightsKept) nights kept"
        return progress.bestStreak > 1 ? "\(kept) · best run \(progress.bestStreak)" : kept
    }

    private struct Month {
        let title: String
        let entries: [NightLogEntry]
    }

    private var months: [Month] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: entries) { entry in
            calendar.dateComponents([.year, .month], from: entry.windowStart)
        }
        return grouped
            .map { components, entries in
                let first = calendar.date(from: components) ?? entries[0].windowStart
                return (first, Month(title: first.formatted(.dateTime.month(.wide).year()), entries: entries))
            }
            .sorted { $0.0 > $1.0 }
            .map(\.1)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            ShellLampDot(level: .steady, size: 22)
            Text("The log is empty")
                .font(DS.Shell.serif(.title3))
                .foregroundStyle(DS.Color.moonlight)
            Text("Light the lamp tonight and the first page is written in the morning.")
                .font(DS.Shell.serif(.callout, weight: .regular))
                .foregroundStyle(DS.Shell.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - A line in the logbook

private struct LogRow: View {
    var entry: NightLogEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            ShellLampDot(level: entry.glyphLevel, size: 14)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            VStack(alignment: .leading, spacing: 3) {
                Text(LogFormat.dateLine(for: entry))
                    .font(DS.Shell.ui(.footnote))
                    .foregroundStyle(DS.Shell.secondary)
                Text(entry.summaryLine)
                    .font(DS.Shell.serif(.body, weight: .regular))
                    .foregroundStyle(DS.Color.moonlight)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - A page of the log

/// The whole morning story for one night, as it was written.
private struct LogPageView: View {
    var entry: NightLogEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(LogFormat.pageTitle(for: entry))
                        .font(DS.Shell.ui(.footnote))
                        .foregroundStyle(DS.Shell.secondary)
                    ShellLampDot(level: entry.glyphLevel, size: 22)
                }

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(entry.storyLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(DS.Shell.serif(.title3, weight: .regular))
                            .foregroundStyle(DS.Color.moonlight)
                            .lineSpacing(6)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let unlock = entry.unlockLine {
                        Text(unlock)
                            .font(DS.Shell.serif(.callout, weight: .regular).italic())
                            .foregroundStyle(DS.Shell.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                keepersNote
                facts
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(DS.Shell.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(DS.Shell.paper, for: .navigationBar)
    }

    private var keepersNote: some View {
        HStack(alignment: .top, spacing: 14) {
            RoundedRectangle(cornerRadius: 1.5).fill(DS.Shell.hairline).frame(width: 3)
            Text(entry.logText)
                .font(DS.Shell.serif(.callout, weight: .regular))
                .foregroundStyle(DS.Color.moonlight.opacity(0.85))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(LogFormat.facts(for: entry), id: \.self) { fact in
                Text(fact)
                    .font(DS.Shell.ui(.footnote, weight: .regular))
                    .foregroundStyle(DS.Shell.secondary)
            }
        }
    }
}

// MARK: - Wording

private enum LogFormat {
    /// "Wed 21 Oct", with a quiet tag for debug fast-forward nights.
    static func dateLine(for entry: NightLogEntry) -> String {
        let day = entry.windowStart.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return entry.isFastForward ? "\(day) · practice night" : day
    }

    static func pageTitle(for entry: NightLogEntry) -> String {
        let day = entry.windowStart.formatted(.dateTime.weekday(.wide).day().month(.wide))
        return entry.isFastForward ? "\(day) · practice night" : day
    }

    /// Plain facts under the story. Neutral on purpose: what happened, never how well.
    static func facts(for entry: NightLogEntry) -> [String] {
        var facts = ["Lamp lit \(entry.litAt.formatted(date: .omitted, time: .shortened)) to \(entry.endedAt.formatted(date: .omitted, time: .shortened))"]
        facts.append(entry.totalUsage < 30 ? "No phone use" : "Phone use \(max(1, Int((entry.totalUsage / 60).rounded()))) min")
        if entry.outcome.keepsStreak, entry.streakAfter > 1 { facts.append("\(entry.streakAfter) nights in a row") }
        return facts
    }
}
