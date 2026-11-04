import SwiftUI
import NightstandCore

/// The player's window as a 24-hour dial with two handles, in the spirit of Apple Health's sleep
/// schedule. The gold arc is the stretch of night the lamp keeps watch over, which is exactly what
/// the game measures (rule: success is measured against YOUR window, never the longest time).
///
/// Orientation: noon at the top, midnight at the bottom, time running clockwise. Sunrise therefore
/// sits on the left and sunset on the right, as the sun appears to a viewer facing south, and a
/// normal night rests in the lower half of the dial like a cradle for the lamp.
struct ScheduleDial: View {
    @Binding var schedule: SleepSchedule
    var size: CGFloat
    /// Selection ticks while dragging, if the player has haptics on.
    var haptics: Bool
    /// True while a handle is held, so a surrounding scroll view can stand still under the finger.
    @Binding var isDragging: Bool

    /// Where on the handle the finger first landed, as minutes from the handle's centre. Dragging is
    /// relative to this, so grabbing the edge of a handle doesn't make the time jump.
    @State private var bedtimeGrab: Double?
    @State private var wakeGrab: Double?

    init(schedule: Binding<SleepSchedule>, size: CGFloat = 230, haptics: Bool = true, isDragging: Binding<Bool> = .constant(false)) {
        _schedule = schedule
        self.size = size
        self.haptics = haptics
        _isDragging = isDragging
    }

    private let trackWidth: CGFloat = 14
    private let knob: CGFloat = 40
    /// Handles snap to this many minutes while dragging; the pickers below allow exact minutes.
    private let snapMinutes = 5

    private var radius: CGFloat { (size - knob) / 2 }
    private var center: CGPoint { CGPoint(x: size / 2, y: size / 2) }
    private var arcTint: SwiftUI.Color { schedule.isValid ? DS.Color.lamp : DS.Color.moonlight.opacity(0.5) }

    var body: some View {
        ZStack {
            Canvas { context, canvasSize in drawTicks(in: &context, size: canvasSize) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            Circle().inset(by: knob / 2)
                .stroke(DS.Shell.card, lineWidth: trackWidth)

            // The window. Trim runs clockwise from 3 o'clock; the rotation moves its start to bedtime.
            Circle().inset(by: knob / 2)
                .trim(from: 0, to: max(0.002, schedule.nominalDuration / 86_400))
                .stroke(arcTint.opacity(0.9), style: StrokeStyle(lineWidth: trackWidth, lineCap: .round))
                .shadow(color: arcTint.opacity(0.35), radius: 8)
                .rotationEffect(.degrees(360 * (0.25 + Double(schedule.bedtime.minutesSinceMidnight) / 1440)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            centerReadout
                .allowsHitTesting(false)

            handle(symbol: "moon.fill", label: "Bedtime", time: schedule.bedtime, grab: $bedtimeGrab) { schedule.bedtime = $0 }
            handle(symbol: "sunrise.fill", label: "Wake up", time: schedule.wake, grab: $wakeGrab) { schedule.wake = $0 }
        }
        .frame(width: size, height: size)
        .coordinateSpace(name: "dial")
        .sensoryFeedback(trigger: schedule) { _, _ in haptics ? .selection : nil }
        .animation(.easeOut(duration: 0.12), value: schedule)
    }

    // MARK: Pieces

    private var centerReadout: some View {
        VStack(spacing: 2) {
            Text(schedule.durationText)
                .font(DS.Shell.serif(.title, weight: .semibold))
                .foregroundStyle(DS.Color.moonlight)
                .contentTransition(.numericText())
            Text("your window")
                .font(DS.Shell.ui(.footnote))
                .foregroundStyle(DS.Shell.secondary)
        }
        .minimumScaleFactor(0.7)
        .lineLimit(1)
        // It lives inside a ring of fixed size; the pickers below are the way in at large sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
    }

    private func handle(symbol: String, label: String, time: ClockTime, grab: Binding<Double?>,
                        set: @escaping (ClockTime) -> Void) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(DS.Color.ink)
            .frame(width: knob, height: knob)
            .background(Circle().fill(DS.Color.moonlight))
            .shadow(color: .black.opacity(0.45), radius: 4, y: 1)
            .contentShape(Circle().inset(by: -4))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("dial"))
                    .onChanged { value in
                        isDragging = true
                        let touched = minutes(at: value.location)
                        if grab.wrappedValue == nil {
                            grab.wrappedValue = Self.wrapped(Double(time.minutesSinceMidnight) - touched)
                        }
                        set(snapped(touched + (grab.wrappedValue ?? 0)))
                    }
                    .onEnded { _ in
                        grab.wrappedValue = nil
                        isDragging = false
                    }
            )
            .position(point(for: time))
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(time.displayText())
            .accessibilityHint("Adjusts by 15 minutes")
            .accessibilityAdjustableAction { direction in
                let delta = direction == .increment ? 15 : -15
                set(ClockTime(minutesSinceMidnight: time.minutesSinceMidnight + delta))
            }
    }

    // MARK: Geometry

    /// Angle (radians, screen coordinates, clockwise from 3 o'clock) for a time of day:
    /// midnight is straight down.
    private func angle(for time: ClockTime) -> Double {
        .pi / 2 + 2 * .pi * Double(time.minutesSinceMidnight) / 1440
    }

    private func point(for time: ClockTime) -> CGPoint {
        let a = angle(for: time)
        return CGPoint(x: center.x + radius * CGFloat(cos(a)), y: center.y + radius * CGFloat(sin(a)))
    }

    /// Minutes since midnight (0..<1440, unsnapped) at a point on the dial.
    private func minutes(at location: CGPoint) -> Double {
        var turns = (atan2(location.y - center.y, location.x - center.x) - .pi / 2) / (2 * .pi)
        turns -= turns.rounded(.down)
        return turns * 1440
    }

    private func snapped(_ minutes: Double) -> ClockTime {
        let steps = (minutes / Double(snapMinutes)).rounded()
        return ClockTime(minutesSinceMidnight: Int(steps) * snapMinutes)   // wraps past midnight
    }

    /// Folds a difference of minutes into -720..<720, the short way round the dial.
    private static func wrapped(_ delta: Double) -> Double {
        var d = (delta + 720).truncatingRemainder(dividingBy: 1440)
        if d < 0 { d += 1440 }
        return d - 720
    }

    private func drawTicks(in context: inout GraphicsContext, size canvasSize: CGSize) {
        let c = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let outer = radius - trackWidth / 2 - 7
        for hour in 0..<24 {
            let a = Double.pi / 2 + 2 * .pi * Double(hour) / 24
            let long = hour % 6 == 0
            let length: CGFloat = long ? 7 : 3.5
            var path = Path()
            let (dx, dy) = (CGFloat(cos(a)), CGFloat(sin(a)))
            path.move(to: CGPoint(x: c.x + outer * dx, y: c.y + outer * dy))
            path.addLine(to: CGPoint(x: c.x + (outer - length) * dx, y: c.y + (outer - length) * dy))
            context.stroke(path, with: .color(DS.Color.moonlight.opacity(long ? 0.45 : 0.22)),
                           style: StrokeStyle(lineWidth: long ? 1.6 : 1.2, lineCap: .round))
        }
    }
}

/// The dial plus two exact pickers and a calm note when the window is out of range.
/// The pickers are the precise, accessible way in; the dial is the pleasant one.
struct ScheduleEditor: View {
    @Binding var schedule: SleepSchedule
    var haptics = true
    var dialSize: CGFloat = 230
    /// True while the dial is being dragged (see `ScheduleDial.isDragging`).
    @Binding var isDragging: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(schedule: Binding<SleepSchedule>, haptics: Bool = true, dialSize: CGFloat = 230, isDragging: Binding<Bool> = .constant(false)) {
        _schedule = schedule
        self.haptics = haptics
        self.dialSize = dialSize
        _isDragging = isDragging
    }

    var body: some View {
        VStack(spacing: 22) {
            ScheduleDial(schedule: $schedule, size: dialSize, haptics: haptics, isDragging: $isDragging)

            // Side by side, or stacked once the text is too large for two columns.
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                timeField("Bedtime", symbol: "moon.fill", time: $schedule.bedtime)
                timeField("Wake up", symbol: "sunrise.fill", time: $schedule.wake)
            }

            if let note = schedule.validationNote {
                Label(note, systemImage: "info.circle")
                    .font(DS.Shell.ui(.footnote))
                    .foregroundStyle(DS.Shell.secondary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }
        }
        .animation(DS.Motion.gentle, value: schedule.isValid)
    }

    private func timeField(_ title: LocalizedStringKey, symbol: String, time: Binding<ClockTime>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
                .font(DS.Shell.ui(.footnote))
                .foregroundStyle(DS.Shell.secondary)
            DatePicker(title, selection: time.asDate(), displayedComponents: .hourAndMinute)
                .datePickerStyle(.compact)
                .labelsHidden()
                .tint(DS.Shell.sage)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DS.Shell.card))
    }
}
