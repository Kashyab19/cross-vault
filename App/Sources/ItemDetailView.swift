import SwiftUI
import VaultKit

struct ItemDetailView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let item: Item

    /// Browse copy (no secrets). Meta-only edits (color, expiry, archive) persist via updateMeta.
    @State private var working: Item
    /// Sensitive values fetched just-in-time per reveal (label -> value). Cleared on exit.
    @State private var revealedValues: [String: String] = [:]
    @State private var copied: String?
    @State private var showDeleteConfirm = false
    @State private var showingEdit = false
    @State private var editSecret: ItemSecret?
    @State private var photosRevealed = false
    @State private var revealedFront: Data?
    @State private var revealedBack: Data?
    @State private var fullImage: IdentifiableImage?
    @State private var expiryEnabled: Bool
    @State private var expiryDate: Date

    private var expiryTemplate: CategoryForm { CategoryForm.template(for: working.category) }

    /// Detail rows: for subscriptions, show the price with its currency symbol and fold the
    /// standalone Currency field into it (no redundant "Currency · USD" row).
    private var visibleFields: [Item.Field] {
        working.fields.compactMap { f in
            guard working.category == .subscription else { return f }
            if f.label == Money.currencyLabel { return nil }
            if f.label == Money.priceLabel, let formatted = Money.formattedPrice(for: working) {
                return Item.Field(label: f.label, value: formatted, sensitive: false)
            }
            return f
        }
    }

    init(item: Item) {
        self.item = item
        _working = State(initialValue: item)
        _expiryEnabled = State(initialValue: item.expiry != nil)
        _expiryDate = State(initialValue: item.expiry ?? Date())
    }

    var body: some View {
        List {
            Section {
                WalletCard(item: working)
                    .padding(.vertical, 8)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(visibleFields, id: \.label) { field in
                    FieldRow(
                        field: field,
                        revealedValue: revealedValues[field.label],
                        onReveal: { reveal(field) },
                        onHide: { withAnimation(.easeInOut(duration: 0.22)) { revealedValues[field.label] = nil } },
                        onCopy: { copy(field) }
                    )
                }
            } header: {
                Text("Details")
            } footer: {
                if let copied {
                    Label("\(copied) copied", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }

            if let expiryLabel = expiryTemplate.expiryLabel {
                Section(expiryLabel) {
                    if let line = Expiry.statusLine(for: working, monthOnly: expiryTemplate.expiryMonthOnly) {
                        Label(line, systemImage: "calendar")
                            .foregroundStyle(Expiry.color(working.expiryStatus()))
                            .font(.subheadline.weight(.medium))
                    }
                    Toggle("Set \(expiryLabel.lowercased())", isOn: $expiryEnabled)
                    if expiryEnabled {
                        if expiryTemplate.expiryMonthOnly {
                            MonthYearPicker(date: $expiryDate)
                        } else {
                            DatePicker("Date", selection: $expiryDate, displayedComponents: .date)
                        }
                    }
                }
                .onChange(of: expiryEnabled) { _, _ in applyExpiry() }
                .onChange(of: expiryDate) { _, _ in applyExpiry() }
            }

            // Card: everything riding on it — the hero of the subscriptions feature.
            if working.category == .creditCard || working.category == .debitCard {
                let subs = model.subscriptions(forCard: working.id)
                if !subs.isEmpty {
                    Section("Subscriptions · \(subs.count)") {
                        ForEach(subs.prefix(3)) { sub in
                            NavigationLink { ItemDetailView(item: sub) } label: { SubscriptionRow(item: sub) }
                        }
                        if subs.count > 3 {
                            NavigationLink { CardSubscriptionsView(card: working) } label: {
                                Text("See all \(subs.count)").font(.subheadline.weight(.medium))
                            }
                        }
                    }
                }
            }

            // Subscription: who pays for it and when it renews.
            if working.category == .subscription {
                Section("Paid with") {
                    if let id = working.linkedItemID, let card = model.item(id: id) {
                        NavigationLink { ItemDetailView(item: card) } label: {
                            Label(card.title, systemImage: "creditcard")
                        }
                    } else {
                        Text("No card linked").foregroundStyle(.secondary)
                    }
                }
                Section("Renewal") {
                    if let line = Expiry.renewalLine(for: working) {
                        Label(line, systemImage: "arrow.clockwise")
                            .foregroundStyle(Expiry.renewalColor(for: working))
                            .font(.subheadline.weight(.medium))
                    }
                    Picker("Billing cycle", selection: Binding(
                        get: { working.billingCycle ?? .monthly },
                        set: { working.billingCycle = $0; persistMeta() }
                    )) {
                        ForEach(Item.BillingCycle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    Toggle("Set renewal date", isOn: $expiryEnabled)
                    if expiryEnabled {
                        DatePicker("Renews on", selection: $expiryDate, displayedComponents: .date)
                    }
                }
                .onChange(of: expiryEnabled) { _, _ in applyExpiry() }
                .onChange(of: expiryDate) { _, _ in applyExpiry() }
            }

            if working.hasImages {
                Section {
                    HStack(spacing: 12) {
                        if working.hasFrontImage { securePhoto(revealedFront, label: "Front") }
                        if working.hasBackImage { securePhoto(revealedBack, label: "Back") }
                    }
                } header: {
                    Text("Photos")
                } footer: {
                    Text(photosRevealed ? "Tap a photo to enlarge. Add or replace in Edit."
                                        : "Hidden for your security — tap to reveal with Face ID.")
                }
            }

            Section {
                CardColorPicker(hex: Binding(
                    get: { working.skin.hexColor },
                    set: { working.skin.hexColor = $0; persistMeta() }
                ))
                .padding(.vertical, 4)
            } header: {
                Text("Appearance")
            }

            Section {
                Button(role: .destructive) { showDeleteConfirm = true } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        .navigationTitle(working.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { beginEdit() }      // gated by biometric (reveals the secret)
            }
        }
        .sheet(isPresented: $showingEdit, onDismiss: refreshFromModel) {
            ItemFormView(editing: working, secret: editSecret)
        }
        .fullScreenCover(item: $fullImage) { FullImageView(image: $0.image) }
        .onDisappear { clearReveals() }
        .confirmationDialog("Delete this item?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task { await model.delete(working); dismiss() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("“\(working.title)” will be permanently deleted. This can't be undone.")
        }
    }

    // MARK: - Photos (just-in-time)

    @ViewBuilder
    private func securePhoto(_ data: Data?, label: String) -> some View {
        ZStack {
            if photosRevealed, let data, let ui = UIImage(data: data) {
                Image(uiImage: ui).resizable().scaledToFill()
                    .frame(height: 104).frame(maxWidth: .infinity).clipped()
                    .onTapGesture { fullImage = IdentifiableImage(image: ui) }
            } else {
                RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground))
                    .frame(height: 104)
                    .overlay(
                        VStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                            Text("Tap to view \(label)").font(.caption2)
                        }.foregroundStyle(.secondary)
                    )
                    .onTapGesture { revealPhotos() }
            }
        }
        .frame(height: 104)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.12)))
    }

    private func revealPhotos() {
        Task {
            guard let secret = await model.revealSecret(for: working) else { return }
            revealedFront = secret.frontImage
            revealedBack = secret.backImage
            withAnimation(.easeInOut(duration: 0.25)) { photosRevealed = true }
        }
    }

    // MARK: - Reveal / copy

    private func reveal(_ field: Item.Field) {
        Task {
            guard let secret = await model.revealSecret(for: working) else { return }
            if let v = secret.values[field.label] {
                withAnimation(.easeInOut(duration: 0.22)) { revealedValues[field.label] = v }
            }
        }
    }

    private func copy(_ field: Item.Field) {
        guard field.isCopyable else { return }
        Task {
            var value = field.value
            if field.sensitive {
                if let v = revealedValues[field.label] {
                    value = v
                } else if let secret = await model.revealSecret(for: working),
                          let v = secret.values[field.label] {
                    value = v
                } else { return }
            }
            UIPasteboard.general.string = value
            withAnimation(.easeInOut(duration: 0.2)) { copied = field.label }
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.easeInOut(duration: 0.2)) { copied = nil }
        }
    }

    private func clearReveals() {
        revealedValues.removeAll()
        revealedFront = nil; revealedBack = nil; photosRevealed = false
    }

    // MARK: - Edit (biometric-gated)

    private func beginEdit() {
        Task {
            guard let secret = await model.revealSecret(for: working) else { return }
            editSecret = secret
            showingEdit = true
        }
    }

    private func refreshFromModel() {
        editSecret = nil
        guard let fresh = model.item(id: item.id) else { return }
        working = fresh
        expiryEnabled = fresh.expiry != nil
        expiryDate = fresh.expiry ?? Date()
    }

    // MARK: - Meta-only edits

    private func persistMeta() {
        let snapshot = working
        Task { await model.update(snapshot) }
    }

    private func applyExpiry() {
        working.expiry = expiryEnabled ? Expiry.endOfDay(expiryDate) : nil
        persistMeta()
    }
}

struct IdentifiableImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

private struct FieldRow: View {
    let field: Item.Field
    let revealedValue: String?
    let onReveal: () -> Void
    let onHide: () -> Void
    let onCopy: () -> Void

    private var isRevealed: Bool { revealedValue != nil }

    private var shown: String {
        if !field.sensitive { return field.value }
        return revealedValue ?? String(repeating: "•", count: 12)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(field.label).font(.caption).foregroundStyle(.secondary)
                Text(shown).font(.body.monospaced())
                    .contentTransition(.opacity)
            }
            Spacer()
            if field.sensitive {
                Button(action: isRevealed ? onHide : onReveal) {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.borderless)
            }
            if field.isCopyable {
                Button(action: onCopy) { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Subscriptions

/// A compact subscription row: name, calm renewal line, and price. Used in the card-detail
/// preview and in the full "Subscriptions on this card" screen.
private struct SubscriptionRow: View {
    let item: Item

    private var price: String? { Money.formattedPrice(for: item) }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.body)
                if let line = Expiry.renewalLine(for: item) {
                    Text(line).font(.caption).foregroundStyle(Expiry.renewalColor(for: item))
                }
            }
            Spacer()
            if let price {
                Text(price).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// The full list of subscriptions billed to one card. Reached via "See all" when a card
/// carries more than a few. Reads live from the model so edits/deletes reflect immediately.
struct CardSubscriptionsView: View {
    @EnvironmentObject var model: AppModel
    let card: Item

    var body: some View {
        List {
            ForEach(model.subscriptions(forCard: card.id)) { sub in
                NavigationLink { ItemDetailView(item: sub) } label: { SubscriptionRow(item: sub) }
            }
        }
        .navigationTitle("Subscriptions")
        .navigationBarTitleDisplayMode(.inline)
    }
}
