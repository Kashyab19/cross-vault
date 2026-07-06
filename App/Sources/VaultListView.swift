import SwiftUI
import VaultKit

/// How each item is drawn. The home is *always* grouped into category sections; this only
/// controls the item style within those sections.
enum WalletViewMode: String, CaseIterable {
    case card, list, grid
    var title: String {
        switch self {
        case .card: return "Card"
        case .list: return "List"
        case .grid: return "Grid"
        }
    }
    var icon: String {
        switch self {
        case .card: return "rectangle.portrait"
        case .list: return "list.bullet"
        case .grid: return "square.grid.2x2"
        }
    }
}

struct VaultListView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("walletViewMode") private var viewMode: WalletViewMode = .list
    @State private var showingAdd = false
    @State private var showingArchived = false
    @State private var showingSettings = false
    @State private var path = NavigationPath()
    @State private var search = ""
    @State private var countryFilter: Item.Country?
    @State private var categoryFilter: Item.Category?
    @State private var showPinLimit = false

    private var filtered: [Item] {
        model.items.filter { item in
            (countryFilter == nil || item.country == countryFilter)
            && (categoryFilter == nil || item.category == categoryFilter)
            && (search.isEmpty || matches(item, search))
        }
    }

    /// Items bin into these sections, in this order. Cards and accounts each fold two related
    /// categories together; everything else stands alone. Empty sections are dropped.
    private static let sectionDefs: [(title: String, categories: [Item.Category])] = [
        ("Cards", [.creditCard, .debitCard]),
        ("Accounts", [.bankAccount, .brokerage]),
        ("Subscriptions", [.subscription]),
        ("Insurance", [.insurance]),
        ("Identifications", [.governmentID]),
        ("Memberships", [.membership]),
        ("Other", [.other]),
    ]

    private var groups: [HomeGroup] {
        var result: [HomeGroup] = []
        // Pinned cuts across categories and sits at the very top. Pinned items are shown here only,
        // not duplicated in their category section.
        let pinned = filtered.filter { $0.isPinned }
        if !pinned.isEmpty { result.append(HomeGroup(title: "Pinned", items: pinned)) }
        for def in VaultListView.sectionDefs {
            let items = filtered.filter { def.categories.contains($0.category) && !$0.isPinned }
            if !items.isEmpty { result.append(HomeGroup(title: def.title, items: items)) }
        }
        return result
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                FilterBar(items: model.items,
                          countryFilter: $countryFilter, categoryFilter: $categoryFilter)
                content
            }
            .navigationTitle("Vault")
            .navigationDestination(for: Item.self) { ItemDetailView(item: $0) }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search cards, banks, last 4…")
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") {
                        Haptics.selection(); showingSettings = true
                    }
                    Button("Lock", systemImage: "lock") { model.lock() }
                    if !model.archivedItems.isEmpty {
                        Button("Archived", systemImage: "archivebox") {
                            Haptics.selection(); showingArchived = true
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    viewModeMenu
                    Button("Add", systemImage: "plus") {
                        Haptics.selection(); showingAdd = true
                    }
                }
            }
            .sheet(isPresented: $showingAdd) { ItemFormView() }
            .sheet(isPresented: $showingArchived) { ArchivedView() }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .alert("Pin limit reached", isPresented: $showPinLimit) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("You can pin up to \(AppModel.maxPins). Unpin one to add another.")
            }
        }
        .overlay {
            if model.showLockCeremony {
                LockCeremonyView { model.showLockCeremony = false }
            }
        }
        .animation(.easeInOut, value: model.showLockCeremony)
    }

    private var viewModeMenu: some View {
        Menu {
            Picker("Style", selection: $viewMode) {
                ForEach(WalletViewMode.allCases, id: \.self) { mode in
                    Label(mode.title, systemImage: mode.icon).tag(mode)
                }
            }
        } label: {
            Image(systemName: viewMode.icon)
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.items.isEmpty {
            EmptyVault(onAdd: { Haptics.selection(); showingAdd = true })
        } else if filtered.isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            switch viewMode {
            case .card: groupedList(full: true)
            case .list: groupedList(full: false)
            case .grid: groupedGrid
            }
        }
    }

    // MARK: - Grouped list (Card = full cards, List = compact rows — both in sticky sections)

    private func groupedList(full: Bool) -> some View {
        List {
            ForEach(groups) { group in
                Section {
                    ForEach(group.items) { item in listRow(item, full: full) }
                } header: {
                    SectionHeader(title: group.title, trailing: headerTrailing(group))
                }
            }
        }
        .listStyle(.plain)
    }

    @ViewBuilder
    private func listRow(_ item: Item, full: Bool) -> some View {
        // Full cards tap through a Button so they get a gentle spring press; compact rows keep
        // the standard list-row tap highlight.
        let tappable = Group {
            if full {
                Button { Haptics.selection(); path.append(item) } label: { WalletCard(item: item) }
                    .buttonStyle(CardPressStyle())
            } else {
                CompactRow(item: item)
                    .contentShape(Rectangle())
                    .onTapGesture { Haptics.selection(); path.append(item) }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { rowSwipeActions(item) }
        .swipeActions(edge: .leading, allowsFullSwipe: true) { pinSwipeAction(item) }

        if full {
            tappable
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 14, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        } else {
            tappable
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        }
    }

    // MARK: - Grouped grid (tiles within each section)

    private var groupedGrid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18, pinnedViews: [.sectionHeaders]) {
                ForEach(groups) { group in
                    Section {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                            GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(group.items) { item in
                                Button { Haptics.selection(); path.append(item) } label: { CardTile(item: item) }
                                    .buttonStyle(CardPressStyle())
                                    .contextMenu {
                                        Button { Task { await togglePin(item) } }
                                            label: { Label(item.isPinned ? "Unpin" : "Pin",
                                                           systemImage: item.isPinned ? "pin.slash" : "pin") }
                                        Button { Task { await model.archive(item) } }
                                            label: { Label("Archive", systemImage: "archivebox") }
                                        Button(role: .destructive) { Task { await model.delete(item) } }
                                            label: { Label("Delete", systemImage: "trash") }
                                    }
                            }
                        }
                        .padding(.horizontal, 16)
                    } header: {
                        SectionHeader(title: group.title, trailing: headerTrailing(group))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Color(.systemBackground))
                    }
                }
            }
            .padding(.vertical, 8)
        }
    }

    // MARK: - Helpers

    /// Section headers show a count — Pinned shows "n/3", Subscriptions shows monthly spend.
    private func headerTrailing(_ group: HomeGroup) -> String {
        if group.title == "Pinned" { return "\(group.items.count)/\(AppModel.maxPins)" }
        if group.title == "Subscriptions" {
            let totals = Money.monthlyTotals(group.items)
            if !totals.isEmpty {
                return totals.map { Money.formatted($0.total, $0.currency) }.joined(separator: " · ") + "/mo"
            }
        }
        return "\(group.items.count)"
    }

    @ViewBuilder
    private func rowSwipeActions(_ item: Item) -> some View {
        Button(role: .destructive) { Task { await model.delete(item) } }
            label: { Label("Delete", systemImage: "trash") }
        Button { Task { await model.archive(item) } }
            label: { Label("Archive", systemImage: "archivebox") }.tint(.orange)
    }

    /// Leading (left-to-right) swipe: pin or unpin. Enforces the 3-pin cap with an alert.
    @ViewBuilder
    private func pinSwipeAction(_ item: Item) -> some View {
        Button {
            Task { await togglePin(item) }
        } label: {
            Label(item.isPinned ? "Unpin" : "Pin", systemImage: item.isPinned ? "pin.slash.fill" : "pin.fill")
        }
        .tint(item.isPinned ? .gray : .yellow)
    }

    private func togglePin(_ item: Item) async {
        if item.isPinned {
            await model.unpin(item)
        } else if model.pinnedCount >= AppModel.maxPins {
            Haptics.selection()
            showPinLimit = true
        } else {
            await model.pin(item)
        }
    }

    private func matches(_ item: Item, _ query: String) -> Bool {
        var hay = [item.title, item.skin.bank ?? "", item.skin.network ?? "",
                   item.country.rawValue, item.category.displayName].joined(separator: " ")
        if let number = item.fields.first(where: { $0.label.lowercased().contains("number") })?.value {
            hay += " " + number.filter(\.isNumber).suffix(4)
        }
        return hay.lowercased().contains(query.lowercased())
    }
}

/// One home section: a display title plus the items that belong to it.
private struct HomeGroup: Identifiable {
    let title: String
    let items: [Item]
    var id: String { title }
}

// MARK: - Shared helpers

private func flag(_ c: Item.Country) -> String {
    switch c { case .us: return "🇺🇸"; case .india: return "🇮🇳"; case .other: return "🌐" }
}

// MARK: - Section header (sticky)

private struct SectionHeader: View {
    let title: String
    let trailing: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Spacer()
            Text(trailing)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.top, 6)
        .padding(.bottom, 2)
    }
}

/// Gentle spring press for tappable cards and tiles — a soft scale-down that springs back.
private struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.spring(response: 0.32, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Compact row (List style)

private struct CompactRow: View {
    let item: Item
    private var base: Color { Color(hex: item.skin.hexColor) ?? .accentColor }

    private var isSubscription: Bool { item.category == .subscription }

    private var subtitle: String {
        if isSubscription {
            return Expiry.renewalLine(for: item) ?? (item.skin.bank ?? "Subscription")
        }
        var parts: [String] = [item.skin.bank ?? item.category.displayName]
        if let l = item.last4 { parts.append("•• \(l)") }
        return parts.joined(separator: "  ·  ")
    }

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(LinearGradient(colors: [base.brightnessAdjusted(0.05), base.brightnessAdjusted(-0.14)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 54, height: 36)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.white.opacity(0.10)))
                .shadow(color: base.opacity(0.18), radius: 3, x: 0, y: 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.body.weight(.medium)).lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(isSubscription ? Expiry.renewalColor(for: item) : .secondary)
                    .lineLimit(1)
            }
            Spacer()
            // Country/photo up top; status (Expired badge or subscription price) anchored bottom-right.
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 6) {
                    if item.hasImages {
                        Image(systemName: "photo").font(.caption2).foregroundStyle(.secondary)
                    }
                    Text(flag(item.country)).font(.subheadline)
                }
                trailingStatus
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var trailingStatus: some View {
        if isSubscription, let price = Money.formattedPrice(for: item) {
            Text(price).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
        } else {
            ExpiryBadge(status: item.expiryStatus(), compact: true)
        }
    }
}

// MARK: - Grid tile

private struct CardTile: View {
    let item: Item
    private var base: Color { Color(hex: item.skin.hexColor) ?? .accentColor }
    private var isSubscription: Bool { item.category == .subscription }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [base, base.brightnessAdjusted(-0.2)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(item.skin.bank ?? item.category.displayName)
                        .font(.caption2.weight(.semibold)).lineLimit(1)
                    Spacer()
                    if item.hasImages { Image(systemName: "photo").font(.system(size: 9)) }
                    Text(flag(item.country)).font(.caption2)
                }
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.footnote.weight(.semibold)).lineLimit(1)
                        if isSubscription, let price = Money.formattedPrice(for: item) {
                            Text(price).font(.system(.caption2, design: .monospaced)).opacity(0.9)
                        } else if let l = item.last4 {
                            Text("•• \(l)").font(.system(.caption2, design: .monospaced)).opacity(0.9)
                        }
                    }
                    Spacer()
                    ExpiryBadge(status: item.expiryStatus(), compact: true)
                }
            }
            .foregroundStyle(.white)
            .padding(11)
        }
        .frame(height: 104)
        .shadow(color: .black.opacity(0.2), radius: 6, x: 0, y: 3)
    }
}

// MARK: - Empty state

private struct EmptyVault: View {
    let onAdd: () -> Void
    var body: some View {
        ContentUnavailableView {
            Label("Your vault is empty", systemImage: "lock.shield")
        } description: {
            Text("Add your first card, account, or ID to get started.")
        } actions: {
            Button("Add item") { onAdd() }.buttonStyle(.borderedProminent)
        }
    }
}

// MARK: - Filter chips (only for types present in the vault)

private struct FilterBar: View {
    let items: [Item]
    @Binding var countryFilter: Item.Country?
    @Binding var categoryFilter: Item.Category?

    private var countries: [Item.Country] {
        let present = Item.Country.allCases.filter { c in items.contains { $0.country == c } }
        guard present.count > 1 || countryFilter != nil else { return [] }
        return Item.Country.allCases.filter { present.contains($0) || countryFilter == $0 }
    }
    private var categories: [Item.Category] {
        let present = Item.Category.allCases.filter { c in items.contains { $0.category == c } }
        guard present.count > 1 || categoryFilter != nil else { return [] }
        return Item.Category.allCases.filter { present.contains($0) || categoryFilter == $0 }
    }

    var body: some View {
        if countries.isEmpty && categories.isEmpty {
            EmptyView()
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(countries, id: \.self) { c in
                        Chip(title: "\(flag(c)) \(c.rawValue)", active: countryFilter == c) {
                            Haptics.selection(); countryFilter = (countryFilter == c) ? nil : c
                        }
                    }
                    if !countries.isEmpty && !categories.isEmpty { Divider().frame(height: 20) }
                    ForEach(categories, id: \.self) { cat in
                        Chip(title: cat.displayName, active: categoryFilter == cat) {
                            Haptics.selection(); categoryFilter = (categoryFilter == cat) ? nil : cat
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
        }
    }
}

private struct Chip: View {
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(active ? Color.accentColor : Color(.secondarySystemBackground),
                            in: Capsule())
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}
