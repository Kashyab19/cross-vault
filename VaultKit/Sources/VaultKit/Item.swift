import Foundation

/// The **browse** model — what's decrypted into memory after unlock. It deliberately holds
/// NO sensitive values and NO photo bytes: sensitive `Field`s carry an empty `value`, and
/// images are represented only by `hasFrontImage`/`hasBackImage` flags. The real secrets live
/// in `ItemSecret`, encrypted with a separate key and only decrypted just-in-time per reveal.
public struct Item: Codable, Identifiable, Equatable, Hashable, Sendable {
    public enum Category: String, Codable, CaseIterable, Sendable {
        case creditCard, debitCard, governmentID, bankAccount, brokerage, insurance, membership, subscription, other

        public var displayName: String {
            switch self {
            case .creditCard: return "Credit Card"
            case .debitCard: return "Debit Card"
            case .governmentID: return "Government ID"
            case .bankAccount: return "Bank Account"
            case .brokerage: return "Brokerage"
            case .insurance: return "Insurance"
            case .membership: return "Membership"
            case .subscription: return "Subscription"
            case .other: return "Other"
            }
        }
    }

    public enum Country: String, Codable, CaseIterable, Sendable {
        case us = "US"
        case india = "IN"
        case other = "XX"
    }

    /// How often a subscription renews. Lets us compute a renewal date that never goes stale.
    public enum BillingCycle: String, Codable, CaseIterable, Sendable {
        case monthly, yearly
        public var displayName: String { self == .monthly ? "Monthly" : "Yearly" }
        var component: Calendar.Component { self == .monthly ? .month : .year }
    }

    public var id: UUID
    public var title: String
    public var category: Category
    public var country: Country
    /// Field metadata + non-sensitive values. Sensitive fields have an EMPTY `value` here.
    public var fields: [Field]
    public var skin: Skin
    public var createdAt: Date
    public var updatedAt: Date
    public var order: Int?
    public var archived: Bool?
    /// Up to 3 items can be pinned to a quick-access section at the top of the home.
    public var pinned: Bool?
    public var expiry: Date?
    /// Last 4 of the primary number — safe to show while browsing (printed on the card face).
    public var last4: String?
    /// For a subscription: the card it's billed to. A generic item→item link (only subscriptions use it today).
    public var linkedItemID: UUID?
    /// For a subscription: how often it renews. Drives `nextRenewal`.
    public var billingCycle: BillingCycle?
    public var hasFrontImage: Bool
    public var hasBackImage: Bool

    public var isArchived: Bool { archived ?? false }
    public var isPinned: Bool { pinned ?? false }
    public var hasImages: Bool { hasFrontImage || hasBackImage }

    public enum ExpiryStatus: Sendable, Equatable { case none, valid, soon, expired }

    public func expiryStatus(asOf now: Date = Date(), soonWindowDays: Int = 60) -> ExpiryStatus {
        // Subscriptions don't "expire" — they renew. Keep them out of the expiry/red machinery.
        if category == .subscription { return .none }
        guard let expiry else { return .none }
        if expiry < now { return .expired }
        if expiry <= now.addingTimeInterval(Double(soonWindowDays) * 86_400) { return .soon }
        return .valid
    }

    /// The next time this subscription bills, rolled forward from its anchor (`expiry`) by the
    /// billing cycle so it's always in the future — it never goes stale or reads as "overdue".
    public func nextRenewal(asOf now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard category == .subscription, let cycle = billingCycle, let anchor = expiry else { return nil }
        if anchor >= now { return anchor }
        let comps = calendar.dateComponents([cycle.component], from: anchor, to: now)
        let elapsed = (cycle == .monthly ? comps.month : comps.year) ?? 0
        var next = calendar.date(byAdding: cycle.component, value: max(0, elapsed), to: anchor) ?? anchor
        if next < now { next = calendar.date(byAdding: cycle.component, value: 1, to: next) ?? next }
        return next
    }

    public init(id: UUID, title: String, category: Category, country: Country,
                fields: [Field], skin: Skin = .init(), createdAt: Date, updatedAt: Date,
                order: Int? = nil, archived: Bool? = nil, pinned: Bool? = nil, expiry: Date? = nil,
                last4: String? = nil, linkedItemID: UUID? = nil, billingCycle: BillingCycle? = nil,
                hasFrontImage: Bool = false, hasBackImage: Bool = false) {
        self.id = id
        self.title = title
        self.category = category
        self.country = country
        self.fields = fields
        self.skin = skin
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.order = order
        self.archived = archived
        self.pinned = pinned
        self.expiry = expiry
        self.last4 = last4
        self.linkedItemID = linkedItemID
        self.billingCycle = billingCycle
        self.hasFrontImage = hasFrontImage
        self.hasBackImage = hasBackImage
    }

    public struct Field: Codable, Equatable, Hashable, Sendable {
        public var label: String
        public var value: String
        public var sensitive: Bool
        public init(label: String, value: String, sensitive: Bool) {
            self.label = label
            self.value = value
            self.sensitive = sensitive
        }

        /// Card security codes (CVV/CVC/CID) must NEVER be copyable.
        public var isCopyable: Bool {
            let l = label.lowercased().replacingOccurrences(of: " ", with: "")
            let blocked = ["cvv", "cvc", "cvn", "cid", "securitycode"]
            return !blocked.contains { l.contains($0) }
        }
    }

    public struct Skin: Codable, Equatable, Hashable, Sendable {
        public var network: String?
        public var bank: String?
        public var hexColor: String?
        public init(network: String? = nil, bank: String? = nil, hexColor: String? = nil) {
            self.network = network
            self.bank = bank
            self.hexColor = hexColor
        }
    }
}

/// The **secret** payload — sensitive field values keyed by label, plus photos. Encrypted with
/// the secret subkey and decrypted only at the instant of a reveal (behind a fresh biometric),
/// then dropped. Never resident in memory during normal browsing.
public struct ItemSecret: Codable, Equatable, Sendable {
    public var id: UUID
    public var values: [String: String]
    public var frontImage: Data?
    public var backImage: Data?

    public init(id: UUID, values: [String: String] = [:],
                frontImage: Data? = nil, backImage: Data? = nil) {
        self.id = id
        self.values = values
        self.frontImage = frontImage
        self.backImage = backImage
    }
}
