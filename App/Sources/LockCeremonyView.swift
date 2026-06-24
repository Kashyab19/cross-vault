import SwiftUI

/// The one-time "lock ceremony" shown right after a card is saved. Security made tangible:
/// the card settles, a lock clicks shut, a haptic fires — then it's gone. This is the moment
/// the product spends its trust budget; everywhere else, security stays invisible.
struct LockCeremonyView: View {
    let onFinished: () -> Void

    @State private var locked = false
    @State private var ringScale: CGFloat = 0.6
    @State private var ringOpacity: Double = 0.0

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.5), lineWidth: 2)
                    .frame(width: 160, height: 160)
                    .scaleEffect(ringScale)
                    .opacity(ringOpacity)

                Image(systemName: locked ? "lock.fill" : "lock.open.fill")
                    .font(.system(size: 64, weight: .semibold))
                    .foregroundStyle(.white)
                    .scaleEffect(locked ? 1.0 : 0.85)
                    .symbolEffect(.bounce, value: locked)
            }
        }
        .transition(.opacity)
        .onAppear { run() }
    }

    private func run() {
        // open -> click shut
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6).delay(0.15)) {
            locked = true
        }
        withAnimation(.easeOut(duration: 0.6).delay(0.15)) {
            ringScale = 1.25
            ringOpacity = 0.9
        }
        withAnimation(.easeIn(duration: 0.3).delay(0.6)) {
            ringOpacity = 0.0
        }
        // haptic exactly as it clicks shut
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.success() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) { onFinished() }
    }
}
