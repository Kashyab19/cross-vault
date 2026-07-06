import SwiftUI
import VaultKit

enum Expiry {
    /// Normalize any picked date to the very end of its day, so "valid through that day" is exact.
    static func endOfDay(_ date: Date) -> Date {
        let cal = Calendar.current
        let start = cal.startOfDay(for: date)
        return cal.date(byAdding: DateComponents(day: 1, second: -1), to: start) ?? date
    }

    static func format(_ date: Date, monthOnly: Bool) -> String {
        let f = DateFormatter()
        f.dateFormat = monthOnly ? "MM/yy" : "d MMM yyyy"
        return f.string(from: date)
    }

    static func daysUntil(_ date: Date, from now: Date = Date()) -> Int {
        Calendar.current.dateComponents([.day], from: now, to: date).day ?? 0
    }

    /// A human status line, e.g. "Expires in 23 days", "Expired 4 days ago", "Valid · 08/29".
    static func statusLine(for item: Item, monthOnly: Bool) -> String? {
        guard let expiry = item.expiry else { return nil }
        let days = daysUntil(expiry)
        switch item.expiryStatus() {
        case .none:    return nil
        case .expired: return days == 0 ? "Expired today" : "Expired \(-days) day\(-days == 1 ? "" : "s") ago"
        case .soon:    return days == 0 ? "Expires today" : "Expires in \(days) day\(days == 1 ? "" : "s")"
        case .valid:   return "Valid · \(format(expiry, monthOnly: monthOnly))"
        }
    }

    static func color(_ status: Item.ExpiryStatus) -> Color {
        switch status {
        case .expired: return .red
        case .soon:    return .orange
        case .valid:   return .green
        case .none:    return .secondary
        }
    }

    // MARK: - Subscriptions (renewal)

    /// Renewal line for a subscription — always future, so it never reads as overdue/red.
    /// "Renews today" · "Renews in 9 days" · "Renews · 4 Mar 2026".
    static func renewalLine(for item: Item, now: Date = Date()) -> String? {
        guard let next = item.nextRenewal(asOf: now) else { return nil }
        let days = daysUntil(next, from: now)
        if days <= 0 { return "Renews today" }
        if days <= 60 { return "Renews in \(days) day\(days == 1 ? "" : "s")" }
        return "Renews · \(format(next, monthOnly: false))"
    }

    /// A calm amber heads-up within 60 days of renewal, otherwise neutral. Never red.
    static func renewalColor(for item: Item, now: Date = Date()) -> Color {
        guard let next = item.nextRenewal(asOf: now) else { return .secondary }
        return daysUntil(next, from: now) <= 60 ? .orange : .secondary
    }
}

/// A small pill shown on cards/rows/tiles when an item is expiring soon or already expired.
struct ExpiryBadge: View {
    let status: Item.ExpiryStatus
    var compact: Bool = false

    var body: some View {
        if status == .expired || status == .soon {
            Text(status == .expired ? "Expired" : "Expiring")
                .font(compact ? .system(size: 9, weight: .bold) : .caption2.weight(.bold))
                .padding(.horizontal, compact ? 5 : 7)
                .padding(.vertical, compact ? 2 : 3)
                .background((status == .expired ? Color.red : Color.orange), in: Capsule())
                .foregroundStyle(.white)
        }
    }
}

/// Month + year wheel for card-style MM/YY expiry. Emits an end-of-month, end-of-day date.
struct MonthYearPicker: View {
    @Binding var date: Date
    @State private var month: Int
    @State private var year: Int
    private let years: [Int]
    private let cal = Calendar.current

    init(date: Binding<Date>) {
        _date = date
        let now = Date()
        let comps = Calendar.current.dateComponents([.year, .month], from: date.wrappedValue)
        let currentYear = Calendar.current.component(.year, from: now)
        years = Array(currentYear...(currentYear + 20))
        _month = State(initialValue: comps.month ?? Calendar.current.component(.month, from: now))
        _year = State(initialValue: comps.year ?? currentYear)
    }

    var body: some View {
        HStack(spacing: 0) {
            Picker("Month", selection: $month) {
                ForEach(1...12, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
            }
            .pickerStyle(.wheel).frame(maxWidth: .infinity).clipped()
            Picker("Year", selection: $year) {
                ForEach(years, id: \.self) { Text(String($0)).tag($0) }
            }
            .pickerStyle(.wheel).frame(maxWidth: .infinity).clipped()
        }
        .frame(height: 120)
        .onChange(of: month) { _, _ in commit() }
        .onChange(of: year) { _, _ in commit() }
        .onAppear { commit() }
    }

    private func commit() {
        var c = DateComponents(); c.year = year; c.month = month + 1; c.day = 1
        if let firstNext = cal.date(from: c),
           let lastDay = cal.date(byAdding: .day, value: -1, to: firstNext) {
            date = Expiry.endOfDay(lastDay)
        }
    }
}
