import SwiftUI
import VaultKit

enum WalletViewMode: String, CaseIterable {
    case card, list, grid
    var title: String { self == .card ? "Card" : self == .list ? "List" : "Grid" }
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
    @AppStorage("walletViewMode") private var viewMode: WalletViewMode = .card
    @State private var showingAdd = false
    @State private var showingArchived = false
    @State private var showingSettings = false
    @State private var path = NavigationPath()
    @State private var search = ""
    @State private var countryFilter: Item.Country?
    @State private var categoryFilter: Item.Category?

    private var canReorder: Bool {
        search.isEmpty && countryFilter == nil && categoryFilter == nil
    }
    private var showsEdit: Bool { canReorder && viewMode != .grid && model.items.count > 1 }

    private var filtered: [Item] {
        model.items.filter { item in
            (countryFilter == nil || item.country == countryFilter)
            && (categoryFilter == nil || item.category == categoryFilter)
            && (search.isEmpty || matches(item, search))
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                FilterBar(items: model.items,
                          countryFilter: $countryFilter, categoryFilter: $categoryFilter)
                content
            }
            .navigationTitle("Wallet")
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
                    if showsEdit { EditButton() }
                    Button("Add", systemImage: "plus") {
                        Haptics.selection(); showingAdd = true
                    }
                }
            }
            .sheet(isPresented: $showingAdd) { AddItemView() }
            .sheet(isPresented: $showingArchived) { ArchivedView() }
            .sheet(isPresented: $showingSettings) { SettingsView() }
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
            Picker("View", selection: $viewMode) {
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
            case .card: listView(full: true)
            case .list: listView(full: false)
            case .grid: gridView
            }
        }
    }

    // MARK: - Layouts

    private func listView(full: Bool) -> some View {
        List {
            ForEach(filtered) { item in
                row(item, full: full)
            }
            .onMove { source, destination in
                Task { await model.move(fromOffsets: source, toOffset: destination) }
            }
        }
        .listStyle(.plain)
    }

    @ViewBuilder
    private func row(_ item: Item, full: Bool) -> some View {
        let tappable = Group {
            if full { WalletCard(item: item) } else { CompactRow(item: item) }
        }
        .contentShape(Rectangle())
        .onTapGesture { Haptics.selection(); path.append(item) }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { Task { await model.delete(item) } }
                label: { Label("Delete", systemImage: "trash") }
            Button { Task { await model.archive(item) } }
                label: { Label("Archive", systemImage: "archivebox") }.tint(.orange)
        }

        if full {
            tappable
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        } else {
            tappable
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        }
    }

    private var gridView: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(filtered) { item in
                    CardTile(item: item)
                        .onTapGesture { Haptics.selection(); path.append(item) }
                        .contextMenu {
                            Button { Task { await model.archive(item) } }
                                label: { Label("Archive", systemImage: "archivebox") }
                            Button(role: .destructive) { Task { await model.delete(item) } }
                                label: { Label("Delete", systemImage: "trash") }
                        }
                }
            }
            .padding(16)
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

// MARK: - Shared helpers

private func last4(_ item: Item) -> String? {
    guard let number = item.fields.first(where: { $0.label.lowercased().contains("number") })?.value
    else { return nil }
    let digits = number.filter(\.isNumber)
    return digits.count >= 4 ? String(digits.suffix(4)) : nil
}

private func flag(_ c: Item.Country) -> String {
    switch c { case .us: return "🇺🇸"; case .india: return "🇮🇳"; case .other: return "🌐" }
}

// MARK: - List (compact) row

private struct CompactRow: View {
    let item: Item
    private var base: Color { Color(hex: item.skin.hexColor) ?? .accentColor }

    private var subtitle: String {
        var parts: [String] = [item.skin.bank ?? item.category.displayName]
        if let l = last4(item) { parts.append("•• \(l)") }
        return parts.joined(separator: "  ·  ")
    }

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(LinearGradient(colors: [base, base.brightnessAdjusted(-0.18)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 54, height: 36)
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.body.weight(.medium)).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if item.hasImages { Image(systemName: "photo").font(.caption2).foregroundStyle(.secondary) }
            Text(flag(item.country)).font(.subheadline)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Grid tile

private struct CardTile: View {
    let item: Item
    private var base: Color { Color(hex: item.skin.hexColor) ?? .accentColor }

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
                Text(item.title).font(.footnote.weight(.semibold)).lineLimit(1)
                if let l = last4(item) {
                    Text("•• \(l)").font(.system(.caption2, design: .monospaced)).opacity(0.9)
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
            Label("Your vault is empty", systemImage: "creditcard")
        } description: {
            Text("Add your first card or ID to get started.")
        } actions: {
            Button("Add card") { onAdd() }.buttonStyle(.borderedProminent)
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
