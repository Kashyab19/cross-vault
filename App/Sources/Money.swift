import SwiftUI
import VaultKit

/// Money formatting for priced items (subscriptions today). Cross-border first: USD + INR lead.
/// Currency is stored as a plain non-sensitive "Currency" field (code like "USD"); price as "Price".
enum Money {
    static let priceLabel = "Price"
    static let currencyLabel = "Currency"

    enum Currency: String, CaseIterable, Identifiable {
        case usd = "USD", inr = "INR", eur = "EUR", gbp = "GBP", cad = "CAD", aud = "AUD"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .usd, .cad, .aud: return "$"
            case .inr:             return "₹"
            case .eur:             return "€"
            case .gbp:             return "£"
            }
        }
        /// Sensible default from where the item lives, so the user rarely has to pick.
        static func `default`(for country: Item.Country) -> Currency {
            switch country {
            case .us:    return .usd
            case .india: return .inr
            case .other: return .usd
            }
        }
    }

    static var currencyCodes: [String] { Currency.allCases.map(\.rawValue) }

    /// The currency chosen for an item (stored field), falling back to the country default.
    static func currency(for item: Item) -> Currency {
        if let code = item.fields.first(where: { $0.label == currencyLabel })?.value,
           let c = Currency(rawValue: code) { return c }
        return .default(for: item.country)
    }

    /// "$9.99" / "₹499" — the stored Price prefixed with its currency symbol. nil when no price.
    static func formattedPrice(for item: Item) -> String? {
        guard let raw = item.fields.first(where: { $0.label == priceLabel })?.value
                .trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        if let f = raw.first, "$₹€£".contains(f) { return raw }   // user already typed a symbol
        return currency(for: item).symbol + raw
    }

    /// Monthly-normalized subscription spend, grouped by currency — for an at-a-glance total.
    static func monthlyTotals(_ items: [Item]) -> [(currency: Currency, total: Double)] {
        var sums: [Currency: Double] = [:]
        for item in items where item.category == .subscription {
            guard let raw = item.fields.first(where: { $0.label == priceLabel })?.value else { continue }
            guard let amount = Double(raw.filter { $0.isNumber || $0 == "." }) else { continue }
            let monthly = item.billingCycle == .yearly ? amount / 12 : amount
            sums[currency(for: item), default: 0] += monthly
        }
        return sums.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    static func formatted(_ amount: Double, _ currency: Currency) -> String {
        let rounded = (amount * 100).rounded() / 100
        let str = rounded == rounded.rounded()
            ? String(format: "%.0f", rounded)
            : String(format: "%.2f", rounded)
        return currency.symbol + str
    }
}
