import SwiftUI

/// A passphrase entry field with a show/hide (eye) toggle. The passphrase is free-form
/// alphanumeric (letters + numbers + symbols); autocorrect and autocapitalization are off
/// so what you type is exactly what's stored.
struct RevealableSecureField: View {
    let placeholder: String
    @Binding var text: String
    var onSubmit: (() -> Void)? = nil

    @State private var revealed = false

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if revealed {
                    TextField(placeholder, text: $text)
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .keyboardType(.asciiCapable)
            .submitLabel(.go)
            .onSubmit { onSubmit?() }

            Button {
                revealed.toggle()
                Haptics.selection()
            } label: {
                Image(systemName: revealed ? "eye.slash" : "eye")
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(revealed ? "Hide passphrase" : "Show passphrase")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}
