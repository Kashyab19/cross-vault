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
        case .subscription:           return Color(hex: "#1F6F5C")!
        default:                      return Color(hex: "#2C3E50")!
        }
    }

    private var last4: String? { item.last4 }

    private var expiryMonthOnly: Bool { CategoryForm.template(for: item.category).expiryMonthOnly }

    var body: some View {
        ZStack(alignment: .topLeading) {
            cardBackground

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(item.skin.bank ?? item.category.displayName)
                        .font(.headline).foregroundStyle(.white)
                    Spacer()
                    ExpiryBadge(status: item.expiryStatus())
                    Text(flag(item.country))
                        .font(.title3)
                }

                if !compact && isCardLike {
                    chip   // refined EMV-style chip — payment cards only
                }

                Spacer()

                if let last4 {
                    Text("••••  ••••  ••••  \(last4)")
                        .font(.system(.callout, design: .monospaced).weight(.medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .kerning(2)
                        .padding(.bottom, 4)
                }

                if !compact, item.category == .subscription, let next = item.nextRenewal() {
                    Text("RENEWS \(Expiry.format(next, monthOnly: false))")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.bottom, 6)
                } else if !compact, item.category != .subscription, let expiry = item.expiry {
                    Text("\(isCardLike ? "VALID THRU " : "VALID UNTIL ")\(Expiry.format(expiry, monthOnly: expiryMonthOnly))")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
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
                            .kerning(0.8)
                    }
                }
            }
            .padding(compact ? 16 : 22)
        }
        .frame(height: compact ? 76 : 200)
    }

    private var cornerRadius: CGFloat { compact ? 16 : 22 }

    /// Soft, airy card surface: a low-contrast gradient, a gentle top-left light, a hairline
    /// edge, and a diffuse tinted float-shadow. No gloss or grain — light through restraint.
    private var cardBackground: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return shape
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: base.brightnessAdjusted(0.06), location: 0),
                        .init(color: base, location: 0.5),
                        .init(color: base.brightnessAdjusted(-0.16), location: 1),
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            .overlay(
                RadialGradient(colors: [.white.opacity(0.18), .clear],
                               center: .topLeading, startRadius: 4,
                               endRadius: compact ? 150 : 260)
                    .clipShape(shape)
            )
            .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 1))
            .shadow(color: base.opacity(compact ? 0 : 0.22),
                    radius: compact ? 0 : 16, x: 0, y: compact ? 0 : 8)
            .shadow(color: .black.opacity(compact ? 0.06 : 0.08),
                    radius: compact ? 2 : 6, x: 0, y: compact ? 1 : 3)
    }

    /// A refined, understated EMV chip with two faint contact lines. Payment cards only.
    private var chip: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: "#EBD79A")!, Color(hex: "#C2A24E")!],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 40, height: 30)
            .overlay(
                VStack(spacing: 5) {
                    Capsule().fill(.black.opacity(0.16)).frame(height: 1)
                    Capsule().fill(.black.opacity(0.16)).frame(height: 1)
                }
                .padding(.horizontal, 7)
            )
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
            .padding(.top, 16)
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
