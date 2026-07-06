import SwiftUI
import VaultKit

/// One input field in a category's form.
struct FieldSpec: Identifiable {
    let label: String
    let sensitive: Bool
    var keyboard: UIKeyboardType = .default
    /// Non-nil ⇒ render a dropdown of these choices instead of a free-text field.
    var options: [String]? = nil
    var id: String { label }
    init(_ label: String, sensitive: Bool, keyboard: UIKeyboardType = .default, options: [String]? = nil) {
        self.label = label; self.sensitive = sensitive; self.keyboard = keyboard; self.options = options
    }
}

/// The kinds of insurance offered in the Insurance Type dropdown. Kept short and cross-border.
enum InsuranceKind {
    static let all: [String] = [
        "Health", "Dental", "Vision", "Life", "Auto",
        "Home", "Renters", "Travel", "Disability", "Other",
    ]
}

/// The right set of fields for each kind of item — so a Government ID isn't asked for a CVV.
struct CategoryForm {
    let issuerLabel: String?     // the "Bank / Provider / Authority" field; nil = none
    let showsNetwork: Bool       // Visa/RuPay etc. — cards only
    let details: [FieldSpec]
    let expiryLabel: String?     // "Expiry" / "Valid Until" / "Renewal Date"; nil = doesn't expire
    let expiryMonthOnly: Bool    // cards use MM/YY; IDs/insurance use a full date

    static func template(for category: Item.Category) -> CategoryForm {
        switch category {
        case .creditCard, .debitCard:
            return .init(issuerLabel: "Bank", showsNetwork: true, details: [
                .init("Number", sensitive: true, keyboard: .numberPad),
                .init("CVV", sensitive: true, keyboard: .numberPad),
            ], expiryLabel: "Expiry", expiryMonthOnly: true)
        case .governmentID:
            return .init(issuerLabel: "Issuing Authority", showsNetwork: false, details: [
                .init("ID Number", sensitive: true),
                .init("Name on ID", sensitive: false),
            ], expiryLabel: "Valid Until", expiryMonthOnly: false)
        case .bankAccount:
            return .init(issuerLabel: "Bank", showsNetwork: false, details: [
                .init("Account Number", sensitive: true, keyboard: .numberPad),
                .init("IFSC / Routing", sensitive: false),
                .init("SWIFT / BIC", sensitive: false),
                .init("Account Type", sensitive: false),
            ], expiryLabel: nil, expiryMonthOnly: false)
        case .brokerage:
            return .init(issuerLabel: "Brokerage", showsNetwork: false, details: [
                .init("Account Number", sensitive: true),
                .init("DP ID / Account Type", sensitive: false),
            ], expiryLabel: nil, expiryMonthOnly: false)
        case .insurance:
            return .init(issuerLabel: "Provider", showsNetwork: false, details: [
                .init("Insurance Type", sensitive: false, options: InsuranceKind.all),
                .init("Policy Number", sensitive: true),
                .init("Member ID", sensitive: true),
                .init("Coverage", sensitive: false),
            ], expiryLabel: "Renewal Date", expiryMonthOnly: false)
        case .membership:
            return .init(issuerLabel: "Provider", showsNetwork: false, details: [
                .init("Member ID", sensitive: true),
            ], expiryLabel: "Expiry", expiryMonthOnly: false)
        case .subscription:
            // Title is the service name (e.g. "Netflix"), so no separate issuer.
            // Renewal is handled by a dedicated Subscription section, so expiryLabel is nil.
            return .init(issuerLabel: nil, showsNetwork: false, details: [
                .init("Price", sensitive: false, keyboard: .decimalPad),
                .init("Currency", sensitive: false, options: Money.currencyCodes),
            ], expiryLabel: nil, expiryMonthOnly: false)
        case .other:
            return .init(issuerLabel: "Issuer", showsNetwork: false, details: [],
                         expiryLabel: nil, expiryMonthOnly: false)
        }
    }
}

struct ItemFormView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    /// nil = adding a new item; non-nil = editing an existing one.
    let editingItem: Item?

    @State private var title: String
    @State private var category: Item.Category
    @State private var country: Item.Country
    @State private var issuer: String
    @State private var network: String
    @State private var notes: String
    @State private var fieldValues: [String: String]
    @State private var colorHex: String?
    @State private var frontImage: Data?
    @State private var backImage: Data?
    @State private var hasExpiry: Bool
    @State private var expiryDate: Date
    @State private var linkedItemID: UUID?
    @State private var billingCycle: Item.BillingCycle

    init(editing item: Item? = nil, secret: ItemSecret? = nil) {
        editingItem = item
        _title = State(initialValue: item?.title ?? "")
        _category = State(initialValue: item?.category ?? .creditCard)
        _country = State(initialValue: item?.country ?? .us)
        _issuer = State(initialValue: item?.skin.bank ?? "")
        _network = State(initialValue: item?.skin.network ?? "")
        _notes = State(initialValue: item?.fields.first { $0.label == "Notes" }?.value ?? "")
        _colorHex = State(initialValue: item?.skin.hexColor ?? CardThemes.defaultHex)
        _frontImage = State(initialValue: secret?.frontImage)
        _backImage = State(initialValue: secret?.backImage)
        _hasExpiry = State(initialValue: item == nil || item?.expiry != nil)
        _expiryDate = State(initialValue: item?.expiry ?? Date())
        _linkedItemID = State(initialValue: item?.linkedItemID)
        _billingCycle = State(initialValue: item?.billingCycle ?? .monthly)

        var values: [String: String] = [:]
        // Non-sensitive values come from the browse item; sensitive come from the revealed secret.
        for f in item?.fields ?? [] where f.label != "Notes" && !f.sensitive { values[f.label] = f.value }
        for (k, v) in secret?.values ?? [:] { values[k] = v }
        // Subscriptions get a currency by default (from country) so the price always shows a symbol.
        if (item?.category ?? .creditCard) == .subscription, (values[Money.currencyLabel] ?? "").isEmpty {
            values[Money.currencyLabel] = Money.Currency.default(for: item?.country ?? .us).rawValue
        }
        _fieldValues = State(initialValue: values)
    }

    private var template: CategoryForm { CategoryForm.template(for: category) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Item") {
                    TextField("Title (e.g. Chase Sapphire, PAN Card)", text: $title)
                    Picker("Category", selection: $category) {
                        ForEach(Item.Category.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    Picker("Country", selection: $country) {
                        Text("🇺🇸 US").tag(Item.Country.us)
                        Text("🇮🇳 India").tag(Item.Country.india)
                        Text("Other").tag(Item.Country.other)
                    }
                }

                if let issuerLabel = template.issuerLabel {
                    Section("Issuer") {
                        TextField(issuerLabel, text: $issuer)
                        if template.showsNetwork {
                            TextField("Network (Visa, RuPay…)", text: $network)
                        }
                    }
                }

                Section("Details") {
                    ForEach(template.details) { spec in
                        if let options = spec.options {
                            Picker(spec.label, selection: binding(for: spec.label)) {
                                Text("Not set").tag("")
                                ForEach(options, id: \.self) { Text($0).tag($0) }
                            }
                        } else {
                            TextField(spec.label, text: binding(for: spec.label))
                                .keyboardType(spec.keyboard)
                        }
                    }
                    TextField("Notes", text: $notes, axis: .vertical)
                }

                if category == .subscription {
                    Section("Subscription") {
                        Picker("Paid with", selection: $linkedItemID) {
                            Text("None").tag(UUID?.none)
                            ForEach(model.paymentCards) { Text($0.title).tag(UUID?.some($0.id)) }
                        }
                        Picker("Billing cycle", selection: $billingCycle) {
                            ForEach(Item.BillingCycle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                        }
                        Toggle("Set renewal date", isOn: $hasExpiry)
                        if hasExpiry {
                            DatePicker("Renews on", selection: $expiryDate, displayedComponents: .date)
                        }
                    }
                }

                if let expiryLabel = template.expiryLabel {
                    Section(expiryLabel) {
                        Toggle("Set \(expiryLabel.lowercased())", isOn: $hasExpiry)
                        if hasExpiry {
                            if template.expiryMonthOnly {
                                MonthYearPicker(date: $expiryDate)
                            } else {
                                DatePicker("Date", selection: $expiryDate, displayedComponents: .date)
                            }
                        }
                    }
                }

                Section {
                    HStack(spacing: 12) {
                        ImageSlot(label: "Front", data: $frontImage)
                        ImageSlot(label: "Back", data: $backImage)
                    }
                } header: {
                    Text("Photos")
                } footer: {
                    Text("Optional. A photo of the front/back captures everything the structured fields miss.")
                }

                Section("Color") {
                    CardColorPicker(hex: $colorHex).padding(.vertical, 4)
                }
            }
            .navigationTitle(editingItem == nil ? "Add Item" : "Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: category) { _, newValue in
                // Switching to a subscription mid-form: seed a currency so the price reads correctly.
                if newValue == .subscription, (fieldValues[Money.currencyLabel] ?? "").isEmpty {
                    fieldValues[Money.currencyLabel] = Money.Currency.default(for: country).rawValue
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(title.isEmpty)
                }
            }
        }
    }

    private func binding(for label: String) -> Binding<String> {
        Binding(get: { fieldValues[label] ?? "" }, set: { fieldValues[label] = $0 })
    }

    private func save() {
        var browseFields: [Item.Field] = []
        var secretValues: [String: String] = [:]
        var handled = Set<String>()

        // Add one field, routing sensitive values into the encrypted secret blob. Empty ⇒ skipped.
        func add(label: String, value: String, sensitive: Bool) {
            let v = value.trimmingCharacters(in: .whitespaces)
            guard !v.isEmpty else { return }
            if sensitive {
                secretValues[label] = v
                browseFields.append(.init(label: label, value: "", sensitive: true))
            } else {
                browseFields.append(.init(label: label, value: v, sensitive: false))
            }
            handled.insert(label)
        }

        // 1. The fields this category's form actually shows.
        for spec in template.details {
            add(label: spec.label, value: fieldValues[spec.label] ?? "", sensitive: spec.sensitive)
        }

        // 2. Preserve any field the item already had that this template doesn't surface, so a
        //    save never silently drops data the form couldn't see (the cause of the wipe bug).
        for f in editingItem?.fields ?? [] where !handled.contains(f.label) && f.label != "Notes" {
            add(label: f.label, value: fieldValues[f.label] ?? f.value, sensitive: f.sensitive)
        }

        let n = notes.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { browseFields.append(.init(label: "Notes", value: n, sensitive: false)) }

        let now = Date()
        let id = editingItem?.id ?? UUID()
        let skin = Item.Skin(network: (template.showsNetwork && !network.isEmpty) ? network : nil,
                             bank: issuer.isEmpty ? nil : issuer,
                             hexColor: colorHex ?? CardThemes.defaultHex)
        let wantsExpiry = category == .subscription ? hasExpiry : (template.expiryLabel != nil && hasExpiry)
        let expiry = wantsExpiry ? Expiry.endOfDay(expiryDate) : nil

        let secret = ItemSecret(id: id, values: secretValues, frontImage: frontImage, backImage: backImage)
        let item = Item(id: id, title: title, category: category, country: country,
                        fields: browseFields, skin: skin,
                        createdAt: editingItem?.createdAt ?? now, updatedAt: now,
                        order: editingItem?.order, archived: editingItem?.archived,
                        pinned: editingItem?.pinned, expiry: expiry,
                        last4: VaultRepository.last4(from: secretValues),
                        linkedItemID: category == .subscription ? linkedItemID : nil,
                        billingCycle: category == .subscription ? billingCycle : nil,
                        hasFrontImage: frontImage != nil, hasBackImage: backImage != nil)
        Task {
            await model.saveItem(item, secret: secret, isNew: editingItem == nil)
            dismiss()
        }
    }
}
