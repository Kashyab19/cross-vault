import SwiftUI

/// Shown once, right after enrollment. This is the durability half of "total trust":
/// the user's lifeline if they ever forget the passphrase or lose the device.
struct RecoveryKeyView: View {
    @Environment(\.dismiss) private var dismiss
    let key: String
    @State private var confirmed = false

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "key.fill")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tint)
            Text("Your recovery key")
                .font(.title2.weight(.semibold))
            Text("Write this down and keep it somewhere safe and offline. It's the only way back in if you forget your passphrase. We can't recover it for you.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Text(key)
                .font(.system(.body, design: .monospaced))
                .padding()
                .frame(maxWidth: .infinity)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                .textSelection(.enabled)

            Button {
                UIPasteboard.general.string = key
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }

            Toggle("I've saved my recovery key", isOn: $confirmed)
                .padding(.horizontal)

            Button {
                dismiss()
            } label: {
                Text("Done").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!confirmed)
        }
        .padding()
        .interactiveDismissDisabled(true)
    }
}
