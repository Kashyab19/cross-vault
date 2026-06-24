import SwiftUI

/// The card color palette — 5 tasteful, muted-premium tones that all carry white text well.
struct CardTheme: Identifiable, Equatable {
    var id: String { hex }
    let name: String
    let hex: String
}

enum CardThemes {
    static let all: [CardTheme] = [
        .init(name: "Navy",    hex: "#1B3A6B"),
        .init(name: "Slate",   hex: "#2C3E50"),
        .init(name: "Forest",  hex: "#0A6E4F"),
        .init(name: "Plum",    hex: "#5B3A8C"),
        .init(name: "Crimson", hex: "#8C2F39"),
    ]
    static var defaultHex: String { all[0].hex }
}

/// A row of 5 color swatches. Binds to an optional hex string.
struct CardColorPicker: View {
    @Binding var hex: String?

    var body: some View {
        HStack(spacing: 14) {
            ForEach(CardThemes.all) { theme in
                Circle()
                    .fill(Color(hex: theme.hex) ?? .gray)
                    .frame(width: 34, height: 34)
                    .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 1))
                    .overlay(
                        Circle().strokeBorder(Color.primary,
                                              lineWidth: hex == theme.hex ? 3 : 0)
                    )
                    .scaleEffect(hex == theme.hex ? 1.08 : 1.0)
                    .animation(.spring(response: 0.25, dampingFraction: 0.6), value: hex)
                    .onTapGesture { Haptics.selection(); hex = theme.hex }
                    .accessibilityLabel(theme.name)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
