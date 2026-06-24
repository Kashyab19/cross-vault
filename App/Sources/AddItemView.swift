import SwiftUI
import VaultKit

/// One input field in a category's form.
struct FieldSpec: Identifiable {
    let label: String
    let sensitive: Bool
    var keyboard: UIKeyboardType = .default
    var id: String { label }
    init(_ label: String, sensitive: Bool, keyboard: UIKeyboardType = .default) {
        self.label = label; self.sensitive = sensitive; self.keyboard = keyboard
    }
}

/// The right set of fields for each kind of item — so a Government ID isn't asked for a CVV.
struct CategoryForm {
    let issuerLabel: String?     // the "Bank / Provider / Authority" field; nil = none
    let showsNetwork: Bool       // Visa/RuPay etc. — cards only
    let details: [FieldSpec]

    static func template(for category: Item.Category) -> CategoryForm {
        switch category {
        case .creditCard, .debitCard:
            return .init(issuerLabel: "Bank", showsNetwork: true, details: [
                .init("Number", sensitive: true, keyboard: .numberPad),
                .init("Expiry", sensitive: false),
                .init("CVV", sensitive: true, keyboard: .numberPad),
            ])
        case .governmentID:
            return .init(issuerLabel: "Issuing Authority", showsNetwork: false, details: [
                .init("ID Number", sensitive: true),
                .init("Name on ID", sensitive: false),
                .init("Valid Until", sensitive: false),
            ])
        case .bankAccount:
            return .init(issuerLabel: "Bank", showsNetwork: false, details: [
                .init("Account Number", sensitive: true, keyboard: .numberPad),
                .init("IFSC / Routing", sensitive: false),
                .init("SWIFT / BIC", sensitive: false),
                .init("Account Type", sensitive: false),
            ])
        case .brokerage:
            return .init(issuerLabel: "Brokerage", showsNetwork: false, details: [
                .init("Account Number", sensitive: true),
                .init("DP ID / Account Type", sensitive: false),
            ])
        case .insurance:
            return .init(issuerLabel: "Provider", showsNetwork: false, details: [
                .init("Policy Number", sensitive: true),
                .init("Coverage", sensitive: false),
                .init("Renewal Date", sensitive: false),
            ])
        case .membership:
            return .init(issuerLabel: "Provider", showsNetwork: false, details: [
                .init("Member ID", sensitive: true),
                .init("Expiry", sensitive: false),
            ])
        case .other:
            return .init(issuerLabel: "Issuer", showsNetwork: false, details: [])
        }
    }
}

struct AddItemView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var category: Item.Category = .creditCard
    @State private var country: Item.Country = .us
    @State private var issuer = ""
    @State private var network = ""
    @State private var notes = ""
    @State private var fieldValues: [String: String] = [:]
    @State private var colorHex: String? = CardThemes.defaultHex
    @State private var frontImage: Data?
    @State private var backImage: Data?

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
                        TextField(spec.label, text: binding(for: spec.label))
                            .keyboardType(spec.keyboard)
                    }
                    TextField("Notes", text: $notes, axis: .vertical)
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
            .navigationTitle("Add Item")
            .navigationBarTitleDisplayMode(.inline)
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
        var fields: [Item.Field] = []
        for spec in template.details {
            let v = (fieldValues[spec.label] ?? "").trimmingCharacters(in: .whitespaces)
            if !v.isEmpty { fields.append(.init(label: spec.label, value: v, sensitive: spec.sensitive)) }
        }
        let n = notes.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { fields.append(.init(label: "Notes", value: n, sensitive: false)) }

        let now = Date()
        let item = Item(
            id: UUID(),
            title: title,
            category: category,
            country: country,
            fields: fields,
            skin: .init(network: (template.showsNetwork && !network.isEmpty) ? network : nil,
                        bank: issuer.isEmpty ? nil : issuer,
                        hexColor: colorHex ?? CardThemes.defaultHex),
            createdAt: now,
            updatedAt: now,
            frontImage: frontImage,
            backImage: backImage
        )
        Task {
            await model.save(item)
            dismiss()
        }
    }
}
