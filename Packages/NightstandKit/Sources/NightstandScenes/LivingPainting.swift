import SwiftUI

// MARK: - Living painting primitives
//
// Widgets and Live Activities can't run code overnight. These views make the scene move anyway,
// using only things the system renderer animates by itself: a timer-driven `ProgressView`
// used as an alpha mask. Verified on the iOS 26.3 simulator Lock Screen (see DECISIONS.md, D-02):
//  - a timer ProgressView inside `.mask` keeps animating;
//  - its track is ~25% opaque, so masking repeatedly crushes "ghosts" (3× → ~1.5%, 5× → ~0.1%);
//  - `.blendMode(.destinationOut)` inside a `.compositingGroup()` erases behind a second, lagged wipe.
// Never pass custom `ProgressViewStyle`s or custom `FormatStyle`s here: the system renderer can't
// decode app types and blanks the whole view.

/// The raw wipe: transparent before `range`, filling left→right during it, opaque after.
struct TimerWipe: View {
    let range: ClosedRange<Date>

    init(_ range: ClosedRange<Date>) {
        // ProgressView(timerInterval:) needs a non-empty range.
        let upper = max(range.upperBound, range.lowerBound.addingTimeInterval(1))
        self.range = range.lowerBound...upper
    }

    var body: some View {
        ProgressView(timerInterval: range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            .progressViewStyle(.linear)
            .tint(.white)
            .scaleEffect(x: 1, y: 600, anchor: .center)
            .accessibilityHidden(true)
    }
}

public extension View {
    /// Reveals this view left-to-right over `range`. Before the range it is invisible;
    /// after, fully visible. Works in widgets and Live Activities with no updates.
    func timerReveal(_ range: ClosedRange<Date>) -> some View {
        // Five passes: three left a ~1.5% ghost that showed on large caption text on the Lock
        // Screen ("reached port" faintly visible hours early); five leave ~0.1%.
        mask { TimerWipe(range) }
            .mask { TimerWipe(range) }
            .mask { TimerWipe(range) }
            .mask { TimerWipe(range) }
            .mask { TimerWipe(range) }
    }

    /// This view pops into existence at `date` (within a second).
    func appears(at date: Date) -> some View {
        timerReveal(date...date.addingTimeInterval(1))
    }

    /// This view vanishes at `date` (within a second).
    func disappears(at date: Date) -> some View {
        ZStack {
            self
            Color.white.appears(at: date).blendMode(.destinationOut)
        }
        .compositingGroup()
    }

    /// Visible only during `range`.
    func visible(during range: ClosedRange<Date>) -> some View {
        appears(at: range.lowerBound).disappears(at: range.upperBound)
    }
}

/// A short window that glides left→right across its frame from `start` to `end`, showing
/// only the slice of `content` beneath it. Over a thin glowing line this reads as a ship's
/// running light crossing the dark water. `trail` is the window's length as a share of the
/// frame width (0.02–0.08 looks right).
public struct TimerGlide<Content: View>: View {
    let start: Date
    let end: Date
    let trail: Double
    let content: Content

    public init(from start: Date, to end: Date, trail: Double = 0.04, @ViewBuilder content: () -> Content) {
        self.start = start
        self.end = max(end, start.addingTimeInterval(60))
        self.trail = min(max(trail, 0.005), 0.5)
        self.content = content()
    }

    public var body: some View {
        let lag = end.timeIntervalSince(start) * trail
        ZStack {
            content.timerReveal(start...end)
            Color.white
                .timerReveal(start.addingTimeInterval(lag)...end.addingTimeInterval(lag))
                .blendMode(.destinationOut)
        }
        .compositingGroup()
    }
}

/// Shows `stops` copies of `content` spread evenly across the frame, one at a time:
/// copy i is visible from start + i·step until start + (i+1)·step, and the last copy stays.
/// Each stop costs six timer views, so keep `stops` small (≤ 8) in Live Activities.
public struct TimerSteps<Content: View>: View {
    let start: Date
    let end: Date
    let stops: Int
    let content: Content

    public init(from start: Date, to end: Date, stops: Int, @ViewBuilder content: () -> Content) {
        self.start = start
        self.end = max(end, start.addingTimeInterval(60))
        self.stops = max(1, stops)
        self.content = content()
    }

    public var body: some View {
        let step = end.timeIntervalSince(start) / Double(stops)
        GeometryReader { geo in
            ForEach(0..<stops, id: \.self) { i in
                let from = start.addingTimeInterval(step * Double(i))
                let x = geo.size.width * (Double(i) + 0.5) / Double(stops)
                Group {
                    if i == stops - 1 {
                        content.appears(at: from)
                    } else {
                        content.visible(during: from...from.addingTimeInterval(step))
                    }
                }
                .position(x: x, y: geo.size.height / 2)
            }
        }
    }
}
