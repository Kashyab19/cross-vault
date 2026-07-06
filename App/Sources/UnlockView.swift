import SwiftUI

struct UnlockView: View {
    @EnvironmentObject var model: AppModel
    @State private var passphrase = ""
    @State private var working = false
    @State private var showPassphrase = false
    @State private var shake = 0
    @State private var appeared = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            lockMark
                .scaleEffect(appeared ? 1 : 0.92)
                .opacity(appeared ? 1 : 0)
                .padding(.bottom, 26)

            VStack(spacing: 6) {
                Text("Cross Vault")
                    .font(.title.weight(.semibold))
                Text("Encrypted and locked")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
            .opacity(appeared ? 1 : 0)

            Spacer()

            VStack(spacing: 14) {
                if model.canUseBiometricUnlock {
                    biometricButton
                    if showPassphrase {
                        passphraseGroup
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    } else {
                        Button("Use passphrase instead") {
                            Haptics.selection()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                showPassphrase = true
                            }
                            focusFieldSoon()
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.tint)
                    }
                } else {
                    passphraseGroup
                }

                if let error = model.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 24)

            Spacer()

            Text("Made by Kashyab")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 8)
        }
        .padding()
        .task {
            // Offer biometrics immediately when available — the one-glance open.
            if model.canUseBiometricUnlock { await model.unlockWithBiometrics() }
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.75)) { appeared = true }
            // No biometrics → passphrase is the only path, so bring up the keyboard.
            if !model.canUseBiometricUnlock { focusFieldSoon() }
        }
    }

    // MARK: - Pieces

    /// A calm lock emblem — symbol set in a soft tinted halo.
    private var lockMark: some View {
        ZStack {
            Circle().fill(Color.accentColor.opacity(0.12))
            Circle().strokeBorder(Color.accentColor.opacity(0.18), lineWidth: 1)
            Image(systemName: "lock.fill")
                .font(.system(size: 38, weight: .regular))
                .foregroundStyle(.tint)
        }
        .frame(width: 104, height: 104)
    }

    private var biometricButton: some View {
        Button {
            Haptics.selection()
            Task { await model.unlockWithBiometrics() }
        } label: {
            Label("Unlock with \(BiometricAuth.name)", systemImage: BiometricAuth.symbol)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private var passphraseGroup: some View {
        VStack(spacing: 12) {
            RevealableSecureField(placeholder: "Passphrase", text: $passphrase,
                                  onSubmit: unlock, focus: $fieldFocused)
                .modifier(Shake(animatableData: CGFloat(shake)))

            Button {
                unlock()
            } label: {
                Text("Unlock").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(passphrase.isEmpty || working)
        }
    }

    // MARK: - Actions

    private func focusFieldSoon() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            fieldFocused = true
        }
    }

    private func unlock() {
        working = true
        Task {
            await model.unlock(passphrase: passphrase)
            working = false
            // Failed attempt: nudge the field and buzz, leaving what they typed in place.
            if model.errorMessage != nil {
                Haptics.error()
                withAnimation(.linear(duration: 0.4)) { shake += 1 }
            }
        }
    }
}

/// A quick horizontal shake — nudges the passphrase field on a failed unlock.
private struct Shake: GeometryEffect {
    var amount: CGFloat = 8
    var shakesPerUnit: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let dx = amount * CGFloat(sin(Double(animatableData) * .pi * Double(shakesPerUnit)))
        return ProjectionTransform(CGAffineTransform(translationX: dx, y: 0))
    }
}
