import SwiftUI
import WidgetKit

// Xcode canvas previews: step through every situation with the timeline scrubber.
// (The in-app debug gallery shows the same views, so they can also be checked in the simulator.)

#Preview("Small", as: .systemSmall) {
    LighthouseWidget()
} timeline: {
    for scenario in SurfaceScenario.allCases { LighthouseEntry.sample(scenario) }
}

#Preview("Medium", as: .systemMedium) {
    LighthouseWidget()
} timeline: {
    for scenario in SurfaceScenario.allCases { LighthouseEntry.sample(scenario) }
}

#Preview("Large", as: .systemLarge) {
    LighthouseWidget()
} timeline: {
    for scenario in SurfaceScenario.allCases { LighthouseEntry.sample(scenario) }
}

#Preview("Lock Screen circular", as: .accessoryCircular) {
    LighthouseWidget()
} timeline: {
    for scenario in SurfaceScenario.allCases { LighthouseEntry.sample(scenario) }
}

#Preview("Lock Screen rectangular", as: .accessoryRectangular) {
    LighthouseWidget()
} timeline: {
    for scenario in SurfaceScenario.allCases { LighthouseEntry.sample(scenario) }
}

#Preview("Lock Screen inline", as: .accessoryInline) {
    LighthouseWidget()
} timeline: {
    for scenario in SurfaceScenario.allCases { LighthouseEntry.sample(scenario) }
}

#Preview("Night Clock", as: .systemSmall) {
    NightClockWidget()
} timeline: {
    for scenario in SurfaceScenario.allCases { LighthouseEntry.sample(scenario) }
}
