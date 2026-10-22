import SwiftUI
import NightstandCore

/// "How nights are scored", in plain words. Every number comes from `GameConstants`, so the copy can
/// never drift from the rules when a threshold is tuned (rules are in D-11 / D-12).
struct ScoringExplainer: View {

    private struct Row: Identifiable {
        let level: LampLevel
        let when: String
        let what: String
        var id: Int { level.rawValue }
    }

    private var rows: [Row] {
        [
            Row(level: .flicker, when: "A glance, about \(Self.minutes(GameConstants.flickerAfter))",
                what: "The lamp flickers, then steadies."),
            Row(level: .dim, when: "About \(Self.minutes(GameConstants.dimAfter))",
                what: "The lamp dims and the ship comes in late."),
            Row(level: .dark, when: "About \(Self.minutes(GameConstants.darkAfter))",
                what: "The lamp goes dark and the ship waits offshore for your next good night."),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Only the hours inside your window count. Phone use during them moves the lamp.")
                .font(DS.Shell.serif(.callout, weight: .regular))
                .foregroundStyle(DS.Color.moonlight)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(rows) { row in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    ShellLampDot(level: row.level, size: 16)
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.when)
                            .font(DS.Shell.ui(.subheadline, weight: .semibold))
                            .foregroundStyle(DS.Color.moonlight)
                        Text(row.what)
                            .font(DS.Shell.ui(.subheadline, weight: .regular))
                            .foregroundStyle(DS.Shell.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }

            Text("Nothing is ever lost. Ships and everything you've built stay.")
                .font(DS.Shell.ui(.subheadline, weight: .medium))
                .foregroundStyle(DS.Shell.sage)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func minutes(_ seconds: TimeInterval) -> String {
        let m = Int(seconds / 60)
        return m == 1 ? "1 min" : "\(m) min"
    }
}
