import StoreKit
import SwiftUI

/// "Support the keeper": three tips, prices from the App Store, and a warm word after. Nothing is
/// unlocked, so nothing here is ever a nudge.
struct TipJarView: View {
    @State private var jar = TipJar()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Nightstand is free, with nothing to unlock. If it helps your nights, a tip keeps the lamp oiled.")
                        .font(DS.Shell.ui(.body, weight: .regular))
                        .foregroundStyle(DS.Shell.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    switch jar.status {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24)
                    case .unavailable:
                        note("Tips aren't available right now.")
                    default:
                        VStack(spacing: 0) {
                            ForEach(Array(jar.tips.enumerated()), id: \.element.id) { index, tip in
                                if index > 0 { Divider().overlay(DS.Shell.hairline).padding(.leading, 16) }
                                row(tip)
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DS.Shell.card))
                    }

                    switch jar.status {
                    case .thanked: note("Thank you. The keeper raises a cup to you.")
                    case .failed: note("That didn't go through. Nothing was added.")
                    default: EmptyView()
                    }
                }
                .padding(24)
            }
            .background(DS.Shell.paper.ignoresSafeArea())
            .navigationTitle("Support the keeper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(DS.Shell.ui(.body, weight: .semibold))
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(DS.Shell.sage)
        .task { await jar.load() }
        .animation(.easeInOut(duration: 0.3), value: jar.status)
    }

    private func row(_ tip: Product) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tip.displayName)
                    .font(DS.Shell.ui(.body))
                    .foregroundStyle(DS.Color.moonlight)
                Text(tip.description)
                    .font(DS.Shell.ui(.footnote, weight: .regular))
                    .foregroundStyle(DS.Shell.secondary)
            }
            Spacer(minLength: 8)
            Button(tip.displayPrice) {
                Feel.tick()
                Task { await jar.buy(tip) }
            }
            .font(DS.Shell.ui(.body, weight: .semibold))
            .foregroundStyle(DS.Color.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Capsule().fill(DS.Color.moonlight))
            .disabled(jar.status == .purchasing)
            .accessibilityLabel("Tip \(tip.displayPrice): \(tip.displayName)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(DS.Shell.ui(.subheadline))
            .foregroundStyle(DS.Color.moonlight)
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
            .transition(.opacity)
    }
}
