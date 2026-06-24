import SwiftUI
import VaultKit

/// The hero visual: a card that mimics a real card's feel. Gradient skin, network mark,
/// chip, masked last-4. Used both in the stacked wallet and (larger) on the detail screen.
struct WalletCard: View {
    let item: Item
    var compact: Bool = false

    private var base: Color { Color(hex: item.skin.hexColor) ?? defaultColor }

    private var isCardLike: Bool {
        item.category == .creditCard || item.category == .debitCard
    }

    private var defaultColor: Color {
        switch item.category {
        case .creditCard, .debitCard: return Color(hex: "#1B3A6B")!
        case .governmentID:           return Color(hex: "#3A3A52")!
        case .bankAccount, .brokerage:return Color(hex: "#0B4F6C")!
        case .insurance:              return Color(hex: "#5B3A8C")!
        default:                      return Color(hex: "#2C3E50")!
        }
    }

    private var last4: String? {
        guard let number = item.fields.first(where: { $0.label.lowercased().contains("number") })?.value else { return nil }
        let digits = number.filter(\.isNumber)
        guard digits.count >= 4 else { return nil }
        return String(digits.suffix(4))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [base.opacity(0.95), base.brightnessAdjusted(-0.22)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(.white.opacity(0.10), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.25), radius: 10, x: 0, y: 6)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(item.skin.bank ?? item.category.displayName)
                        .font(.headline).foregroundStyle(.white)
                    Spacer()
                    Text(flag(item.country))
                        .font(.title3)
                }

                if !compact && isCardLike {
                    // chip — only for payment cards
                    RoundedRectangle(cornerRadius: 5)
                        .fill(LinearGradient(colors: [Color(hex: "#E7C873")!, Color(hex: "#B8923B")!],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 42, height: 32)
                        .padding(.top, 18)
                }

                Spacer()

                if let last4 {
                    Text("••••  ••••  ••••  \(last4)")
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.bottom, 6)
                }

                HStack(alignment: .bottom) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    if let network = item.skin.network {
                        Text(network.uppercased())
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.95))
                    }
                }
            }
            .padding(compact ? 16 : 20)
        }
        .frame(height: compact ? 76 : 200)
    }

    private func flag(_ c: Item.Country) -> String {
        switch c { case .us: return "🇺🇸"; case .india: return "🇮🇳"; case .other: return "🌐" }
    }
}

extension Color {
    /// Crude brightness shift for gradient ends.
    func brightnessAdjusted(_ delta: Double) -> Color {
        let ui = UIColor(self)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: Double(h), saturation: Double(s),
                     brightness: max(0, min(1, Double(b) + delta)), opacity: Double(a))
    }
}
