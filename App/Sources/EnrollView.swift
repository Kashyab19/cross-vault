import SwiftUI

struct EnrollView: View {
    @EnvironmentObject var model: AppModel
    @State private var passphrase = ""
    @State private var confirm = ""
    @State private var working = false

    private var canContinue: Bool {
        passphrase.count >= 8 && passphrase == confirm && !working
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "lock.shield")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.tint)
            VStack(spacing: 8) {
                Text("Create your vault")
                    .font(.title2.weight(.semibold))
                Text("One passphrase locks everything. We never see it, and it can't be reset — so make it memorable.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal)

            VStack(spacing: 12) {
                RevealableSecureField(placeholder: "Passphrase (8+ characters)", text: $passphrase)
                RevealableSecureField(placeholder: "Confirm passphrase", text: $confirm)
            }
            .padding(.horizontal)

            Button {
                working = true
                Task { await model.enroll(passphrase: passphrase); working = false }
            } label: {
                Text("Create vault").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canContinue)
            .padding(.horizontal)

            Spacer()

            Text("Made by Kashyab")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
        .padding()
    }
}
