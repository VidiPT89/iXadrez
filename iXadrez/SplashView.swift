import SwiftUI

/// The opening moment: the mark of the app and what it is for, gone in a couple of seconds.
struct SplashView: View {
    @ObservedObject var loc = Loc.shared
    var onDismiss: () -> Void

    @State private var shown = false
    @State private var dismissed = false
    private let duration: Double = 2.2

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 18) {
                Image("Logo")
                    .resizable()
                    .frame(width: 124, height: 124)
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
                    .shadow(color: Theme.violet.opacity(0.55), radius: 34)
                    .scaleEffect(shown ? 1 : 0.82)
                    .accessibilityHidden(true)
                Text(loc.t("introTitle"))
                    .font(Theme.font(40, .heavy))
                    .foregroundColor(Theme.ink)
                Text(loc.t("introText"))
                    .font(Theme.font(15))
                    .foregroundColor(Theme.inkDim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }
            .padding(32)
            .opacity(shown ? 1 : 0)

            VStack {
                Spacer()
                Button(loc.t("introSkip")) { finish() }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("intro-skip")
                    .padding(.bottom, 28)
            }
        }
        .onAppear {
            withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .spring(response: 0.6, dampingFraction: 0.75)) { shown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { finish() }
        }
    }

    private func finish() {
        guard !dismissed else { return }
        dismissed = true
        onDismiss()
    }
}
