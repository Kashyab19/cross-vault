import SwiftUI

/// A passphrase entry field with a show/hide (eye) toggle and a soft focus ring. The passphrase
/// is free-form (letters + numbers + symbols); autocorrect and autocapitalization are off so
/// what you type is exactly what's stored. Pass `focus` to drive/observe focus from a parent.
struct RevealableSecureField: View {
    let placeholder: String
    @Binding var text: String
    var onSubmit: (() -> Void)? = nil
    var focus: FocusState<Bool>.Binding? = nil

    @FocusState private var localFocus: Bool
    @State private var revealed = false

    private var isFocused: Bool { focus?.wrappedValue ?? localFocus }

    var body: some View {
        let field = Group {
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

        return HStack(spacing: 8) {
            if let focus {
                field.focused(focus)
            } else {
                field.focused($localFocus)
            }

            Button {
                revealed.toggle()
                Haptics.selection()
            } label: {
                Image(systemName: revealed ? "eye.slash" : "eye")
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(revealed ? "Hide passphrase" : "Show passphrase")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(Color(.secondarySystemBackground),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isFocused ? Color.accentColor.opacity(0.55) : .clear, lineWidth: 1.5)
        )
        .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}
