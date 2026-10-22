import SwiftUI
import NightstandCore
import NightstandScenes

/// A code-drawn picture of what the player is about to do: an iPhone on its side on a charging stand,
/// glowing red on a nightstand in the dark, showing the night scene exactly as StandBy would.
///
/// The screen shows the real `NightSceneView` at its design size (374×160) scaled to the same share of
/// the display that StandBy gives the Lock Screen view (2× on an 852-wide screen), then put through the
/// red night-mode approximation. So the mock is honest: what you see is what the nightstand will show.
struct StandByMock: View {
    var world: WorldSnapshot = .lighthouse(ships: 3)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    // The mock is drawn in a fixed 320×214 box and scaled with its container.
    private let canvas = CGSize(width: 320, height: 214)
    private let phone = CGSize(width: 254, height: 122)
    private let bezel: CGFloat = 5
    private let nightRed = SwiftUI.Color(red: 1, green: 0.13, blue: 0.08)

    var body: some View {
        ZStack {
            glow
            table
            stand
            phoneBody
        }
        .frame(width: canvas.width, height: canvas.height)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4.2).repeatForever(autoreverses: true)) { breathing = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("An iPhone on its side on a charging stand, showing the lighthouse in red on black.")
    }

    // MARK: Pieces

    /// The phone lights the room: a soft red pool around it and across the table.
    private var glow: some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [nightRed.opacity(0.34), nightRed.opacity(0.08), .clear],
                                     center: .center, startRadius: 8, endRadius: 180))
                .frame(width: 360, height: 230)
                .position(x: canvas.width / 2, y: 112)
            Ellipse()
                .fill(nightRed.opacity(0.22))
                .frame(width: 230, height: 14)
                .blur(radius: 9)
                .position(x: canvas.width / 2, y: 204)
        }
        .opacity(breathing ? 1 : 0.72)
    }

    private var table: some View {
        Capsule()
            .fill(SwiftUI.Color.white.opacity(0.11))
            .frame(width: canvas.width, height: 5)
            .position(x: canvas.width / 2, y: 204.5)
    }

    private var stand: some View {
        ZStack {
            // Cable running off to the right.
            Path { path in
                path.move(to: CGPoint(x: 214, y: 197))
                path.addCurve(to: CGPoint(x: 322, y: 192),
                              control1: CGPoint(x: 252, y: 203), control2: CGPoint(x: 284, y: 188))
            }
            .stroke(SwiftUI.Color.white.opacity(0.22), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))

            // Base and neck.
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(standGradient)
                .frame(width: 112, height: 8)
                .position(x: canvas.width / 2, y: 198)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(standGradient)
                .frame(width: 18, height: 26)
                .position(x: canvas.width / 2, y: 183)
        }
    }

    private var standGradient: LinearGradient {
        LinearGradient(colors: [SwiftUI.Color(white: 0.30), SwiftUI.Color(white: 0.14)], startPoint: .top, endPoint: .bottom)
    }

    private var phoneBody: some View {
        ZStack {
            // Side buttons, standing a hair proud of the frame.
            Capsule().fill(SwiftUI.Color(white: 0.24)).frame(width: 34, height: 3)
                .position(x: phone.width - 62, y: -0.5)
            Capsule().fill(SwiftUI.Color(white: 0.24)).frame(width: 3, height: 22)
                .position(x: -0.5, y: phone.height / 2 - 24)

            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(LinearGradient(colors: [SwiftUI.Color(white: 0.32), SwiftUI.Color(white: 0.12)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(SwiftUI.Color.white.opacity(0.2), lineWidth: 1)

            screen
                .frame(width: phone.width - bezel * 2, height: phone.height - bezel * 2)
                .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
        }
        .frame(width: phone.width, height: phone.height)
        // Leans back a few degrees, as it does on a stand, so it reads as a phone and not a monitor.
        .rotation3DEffect(.degrees(-9), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.45)
        .position(x: canvas.width / 2, y: 170 - phone.height / 2)
        .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
    }

    /// What StandBy shows: the night scene in deep red on black, with the Dynamic Island on the left edge.
    private var screen: some View {
        ZStack {
            SwiftUI.Color.black
            NightSceneView(sceneConfiguration)
                .frame(width: 374, height: 160)
                .scaleEffect(0.57)
            // The Dynamic Island: black on black, so only a hair of outline gives it away.
            Capsule()
                .fill(SwiftUI.Color.black)
                .overlay(Capsule().strokeBorder(SwiftUI.Color.white.opacity(0.16), lineWidth: 0.8))
                .frame(width: 8, height: 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 8)
        }
        .standByNightMode()
    }

    /// 2:14 in the morning, three hours and forty-four minutes into an eight-hour night.
    private var sceneConfiguration: NightSceneConfiguration {
        let calendar = Calendar.current
        let start = calendar.date(bySettingHour: 22, minute: 30, second: 0, of: Date()) ?? Date()
        let wake = start.addingTimeInterval(8 * 3600)
        let moment = start.addingTimeInterval((3 * 60 + 44) * 60)
        return NightSceneConfiguration(world: world, lamp: .steady, voyage: start...wake, wake: wake, at: moment,
                                       clock: .fixed(moment), caption: .litSince(start), rendering: .snapshot)
    }
}
