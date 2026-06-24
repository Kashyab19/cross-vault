import SwiftUI

struct UnlockView: View {
    @EnvironmentObject var model: AppModel
    @State private var passphrase = ""
    @State private var working = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.tint)
            Text("Cross Vault")
                .font(.title.weight(.semibold))

            // Primary path: biometric login (one glance).
            if model.canUseBiometricUnlock {
                Button {
                    Task { await model.unlockWithBiometrics() }
                } label: {
                    Label("Unlock with \(BiometricAuth.name)", systemImage: BiometricAuth.symbol)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)
            }

            // Secondary path: passphrase (with reveal toggle).
            VStack(spacing: 12) {
                RevealableSecureField(placeholder: "Passphrase", text: $passphrase, onSubmit: unlock)

                // Prominent only when biometrics aren't available to lead with.
                if model.canUseBiometricUnlock {
                    passphraseButton.buttonStyle(.bordered)
                } else {
                    passphraseButton.buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal)

            if let error = model.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
            Spacer()
        }
        .padding()
        .task {
            // Offer biometrics immediately when available — the one-glance open.
            if model.canUseBiometricUnlock { await model.unlockWithBiometrics() }
        }
    }

    private var passphraseButton: some View {
        Button {
            unlock()
        } label: {
            Text("Unlock with passphrase").frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .disabled(passphrase.isEmpty || working)
    }

    private func unlock() {
        working = true
        Task { await model.unlock(passphrase: passphrase); working = false }
    }
}
