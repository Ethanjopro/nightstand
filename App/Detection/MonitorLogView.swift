import NightstandCore
import SwiftUI

/// What the Screen Time monitor and the detector wrote overnight, newest last. For the debug menu
/// and for Stage 2: the monitor extension runs unseen, and this is how a real night gets read back.
struct MonitorLogView: View {
    @State private var lines: [String] = []

    var body: some View {
        List {
            if lines.isEmpty {
                Text("Nothing yet. Lines appear when the lamp is lit with Screen Time on, and as the monitor hears from it.")
                    .font(DS.Font.label(14))
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .listStyle(.plain)
        .navigationTitle("StandBy & Screen Time log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Refresh", systemImage: "arrow.clockwise", action: reload)
                if !lines.isEmpty {
                    ShareLink(item: lines.joined(separator: "\n"))
                }
            }
        }
        .onAppear(perform: reload)
    }

    private func reload() {
        lines = MonitorLog.recentLines(limit: MonitorLog.maximumLines)
    }
}
