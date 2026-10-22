import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

/// The surface gallery: the verification screen for everything that lives outside the app. It renders
/// the real widget and Live Activity views from `Shared/Surfaces` (not copies) at the sizes the system
/// gives them, once per scenario, so the Definition of Done can be checked in the simulator:
/// the night scene, red-monochrome night mode, the Lock Screen and StandBy presentations, Dynamic Island
/// and every widget family.
///
/// Built for screenshots: a scenario bar jumps straight to a section, "Red night" applies the
/// StandBy night-mode approximation to every surface, and the labels can be switched off.
struct SurfaceGalleryView: View {

    @Environment(\.dismiss) private var dismiss
    @State private var tone: GalleryTone = .colour
    @State private var showsLabels = true
    /// One moment for every sample, so surfaces in a section agree with each other.
    @State private var sampleDate = Date()

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 44) {
                        ForEach(SurfaceScenario.allCases) { scenario in
                            ScenarioSection(scenario: scenario, tone: tone, showsLabels: showsLabels, now: sampleDate)
                                .id(scenario)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 20)
                }
                .safeAreaInset(edge: .top, spacing: 0) { controls(proxy) }
            }
            .background(DS.Shell.paper.ignoresSafeArea())
            .navigationTitle("Surface gallery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(DS.Shell.paper, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(DS.Shell.ui(.body, weight: .semibold))
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button { showsLabels.toggle() } label: {
                        Image(systemName: showsLabels ? "tag.fill" : "tag.slash")
                    }
                    .accessibilityLabel(showsLabels ? "Hide labels" : "Show labels")
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(DS.Shell.sage)
    }

    private func controls(_ proxy: ScrollViewProxy) -> some View {
        VStack(spacing: 10) {
            Picker("Tone", selection: $tone) {
                ForEach(GalleryTone.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SurfaceScenario.allCases) { scenario in
                        Button(scenario.galleryTitle) {
                            withAnimation(DS.Motion.gentle) { proxy.scrollTo(scenario, anchor: .top) }
                        }
                        .font(DS.Shell.ui(.footnote, weight: .semibold))
                        .foregroundStyle(DS.Color.moonlight)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(Capsule().fill(DS.Shell.card))
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(DS.Shell.paper.opacity(0.96))
    }
}

// MARK: - Tone

/// Colour as drawn, or the StandBy night-mode approximation (grayscale mapped to red on black).
private enum GalleryTone: String, CaseIterable, Identifiable {
    case colour, redNight
    var id: String { rawValue }
    var title: String { self == .colour ? "Colour" : "Red night" }
    var isRed: Bool { self == .redNight }
}

private extension SurfaceScenario {
    var galleryTitle: String {
        switch self {
        case .firstEvening: "First evening"
        case .dusk: "Dusk"
        case .night: "Night"
        case .nightDim: "Night, dim"
        case .nightDark: "Night, dark"
        case .morning: "Morning"
        case .townDay: "Town, day"
        }
    }
}

// MARK: - One scenario

private struct ScenarioSection: View {
    var scenario: SurfaceScenario
    var tone: GalleryTone
    var showsLabels: Bool
    var now: Date

    private struct WidgetSpec: Identifiable {
        let family: WidgetFamily
        let name: String
        let size: CGSize
        var id: String { name }
    }

    private static let widgetSpecs = [
        WidgetSpec(family: .systemSmall, name: "systemSmall", size: CGSize(width: 158, height: 158)),
        WidgetSpec(family: .systemMedium, name: "systemMedium", size: CGSize(width: 338, height: 158)),
        WidgetSpec(family: .systemLarge, name: "systemLarge", size: CGSize(width: 338, height: 354)),
        WidgetSpec(family: .accessoryCircular, name: "accessoryCircular", size: CGSize(width: 72, height: 72)),
        WidgetSpec(family: .accessoryRectangular, name: "accessoryRectangular", size: CGSize(width: 160, height: 72)),
        WidgetSpec(family: .accessoryInline, name: "accessoryInline", size: CGSize(width: 230, height: 24)),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 2) {
                Text(scenario.galleryTitle)
                    .font(DS.Shell.serif(.title2))
                    .foregroundStyle(DS.Color.moonlight)
                if showsLabels {
                    Text(".\(scenario.rawValue)")
                        .font(DS.Shell.mono(.caption))
                        .foregroundStyle(DS.Shell.secondary)
                }
            }
            .padding(.horizontal, 8)

            if let (attributes, state) = ActivitySamples.make(scenario, now: now) {
                liveActivity(attributes: attributes, state: state)
            }
            widgets
        }
    }

    // MARK: Widgets

    private var widgets: some View {
        GalleryFlow(spacing: 18) {
            ForEach(Self.widgetSpecs) { spec in
                Plate(title: spec.name, size: spec.size, showsLabel: showsLabels) {
                    widget(spec)
                }
            }
        }
    }

    @ViewBuilder
    private func widget(_ spec: WidgetSpec) -> some View {
        let entry = LighthouseEntry.sample(scenario, now: now)
        let content = LighthouseWidgetView(entry: entry, family: spec.family)
            .frame(width: spec.size.width, height: spec.size.height)

        switch spec.family {
        case .accessoryCircular:
            // Lock Screen accessories render in the system's monochrome "vibrant" style, so they are
            // always shown without colour, on a stand-in for the wallpaper.
            content
                .grayscale(1)
                .background(Circle().fill(.white.opacity(0.16)))
                .clipShape(Circle())
                .padding(10)
                .background(LockScreenBackdrop())
                .standByNightMode(tone.isRed)
        case .accessoryRectangular:
            content
                .grayscale(1)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.16)))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(10)
                .background(LockScreenBackdrop())
                .standByNightMode(tone.isRed)
        case .accessoryInline:
            content
                .grayscale(1)
                .foregroundStyle(.white)
                .padding(10)
                .background(LockScreenBackdrop())
                .standByNightMode(tone.isRed)
        default:
            content
                .background(SwiftUI.Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .standByNightMode(tone.isRed)
        }
    }

    // MARK: Live Activity

    private func liveActivity(attributes: NightActivityAttributes, state: NightActivityAttributes.ContentState) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            Plate(title: "Lock Screen Live Activity", size: CGSize(width: 374, height: 160), showsLabel: showsLabels) {
                lockScreen(attributes, state)
                    .standByNightMode(tone.isRed)
            }

            // StandBy shows the Lock Screen presentation at 2×, filling the landscape display.
            Plate(title: "StandBy (Lock Screen view ×2)", size: CGSize(width: 852, height: 393), showsLabel: showsLabels) {
                ScrollView(.horizontal, showsIndicators: false) {
                    ZStack {
                        SwiftUI.Color.black
                        lockScreen(attributes, state).scaleEffect(2)
                    }
                    .frame(width: 852, height: 393)
                    .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 44, style: .continuous).strokeBorder(.white.opacity(0.14)))
                    .standByNightMode(tone.isRed)
                }
                .frame(height: 393)
            }

            GalleryFlow(spacing: 18) {
                Plate(title: "Dynamic Island compact", size: CGSize(width: 250, height: 37), showsLabel: showsLabels) {
                    HStack(spacing: 0) {
                        NightActivityCompactLeadingView(state: state)
                            .frame(width: 44, height: 37)
                        Spacer(minLength: 0)
                        NightActivityCompactTrailingView(attributes: attributes, state: state)
                            .frame(width: 64, height: 37)
                    }
                    .padding(.horizontal, 10)
                    .frame(width: 250, height: 37)
                    .background(Capsule().fill(SwiftUI.Color.black))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
                    .standByNightMode(tone.isRed)
                }
                Plate(title: "Dynamic Island minimal", size: CGSize(width: 37, height: 37), showsLabel: showsLabels) {
                    NightActivityMinimalView(state: state)
                        .padding(7)
                        .frame(width: 37, height: 37)
                        .background(Circle().fill(SwiftUI.Color.black))
                        .overlay(Circle().strokeBorder(.white.opacity(0.14)))
                        .standByNightMode(tone.isRed)
                }
                Plate(title: "StandBy first view (minimal ×3)", size: CGSize(width: 84, height: 84), showsLabel: showsLabels) {
                    NightActivityMinimalView(state: state)
                        .frame(width: 28, height: 28)
                        .scaleEffect(3)
                        .frame(width: 84, height: 84)
                        .background(Circle().fill(SwiftUI.Color.black))
                        .overlay(Circle().strokeBorder(.white.opacity(0.14)))
                        .standByNightMode(tone.isRed)
                }
            }

            Plate(title: "Dynamic Island expanded", size: CGSize(width: 370, height: 160), showsLabel: showsLabels) {
                NightActivityExpandedView(attributes: attributes, state: state)
                    .padding(.horizontal, 14)
                    .frame(width: 370, height: 160)
                    .background(SwiftUI.Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 44, style: .continuous).strokeBorder(.white.opacity(0.14)))
                    .standByNightMode(tone.isRed)
            }
        }
    }

    /// The Lock Screen presentation in its real container (the wrapper tints the activity black).
    private func lockScreen(_ attributes: NightActivityAttributes, _ state: NightActivityAttributes.ContentState) -> some View {
        NightActivityLockScreenView(attributes: attributes, state: state)
            .frame(width: 374, height: 160)
            .background(SwiftUI.Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - Furniture

/// A surface with its name and exact size above it, so a screenshot documents itself.
private struct Plate<Content: View>: View {
    var title: String
    var size: CGSize
    var showsLabel: Bool
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsLabel {
                Text("\(title) · \(Int(size.width))×\(Int(size.height))")
                    .font(DS.Shell.mono(.caption2))
                    .foregroundStyle(DS.Shell.secondary)
            }
            content
        }
    }
}

/// A stand-in for a Lock Screen wallpaper behind accessory widgets.
private struct LockScreenBackdrop: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(LinearGradient(colors: [SwiftUI.Color(red: 0.16, green: 0.18, blue: 0.30), SwiftUI.Color(red: 0.05, green: 0.05, blue: 0.10)],
                                 startPoint: .top, endPoint: .bottom))
    }
}

/// Lays surfaces out left to right and wraps, so small widgets sit side by side and wide ones get a row.
private struct GalleryFlow: Layout {
    var spacing: CGFloat = 16

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
