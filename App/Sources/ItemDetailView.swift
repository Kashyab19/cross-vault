import SwiftUI
import VaultKit

struct ItemDetailView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let item: Item

    /// Editable working copy (color + photos persist via model.update on change).
    @State private var working: Item
    /// Labels of sensitive fields currently revealed (Face-ID gated, auto re-masks).
    @State private var revealed: Set<String> = []
    @State private var copied: String?
    @State private var showDeleteConfirm = false

    init(item: Item) {
        self.item = item
        _working = State(initialValue: item)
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
                ForEach(working.fields, id: \.label) { field in
                    FieldRow(
                        field: field,
                        isRevealed: revealed.contains(field.label),
                        onReveal: { reveal(field) },
                        onHide: { revealed.remove(field.label) },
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

            Section {
                HStack(spacing: 12) {
                    ImageSlot(label: "Front", data: imageBinding(\.frontImage))
                    ImageSlot(label: "Back", data: imageBinding(\.backImage))
                }
            } header: {
                Text("Photos")
            }

            Section {
                CardColorPicker(hex: Binding(
                    get: { working.skin.hexColor },
                    set: { working.skin.hexColor = $0; persist() }
                ))
                .padding(.vertical, 4)
            } header: {
                Text("Appearance")
            }

            Section {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        .navigationTitle(working.title)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { revealed.removeAll() }
        .confirmationDialog("Delete this item?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task { await model.delete(working); dismiss() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("“\(working.title)” will be permanently deleted. This can't be undone.")
        }
    }

    private func imageBinding(_ keyPath: WritableKeyPath<Item, Data?>) -> Binding<Data?> {
        Binding(
            get: { working[keyPath: keyPath] },
            set: { working[keyPath: keyPath] = $0; persist() }
        )
    }

    private func persist() {
        let snapshot = working
        Task { await model.update(snapshot) }
    }

    private func reveal(_ field: Item.Field) {
        Task {
            if await model.revealAuthorized() {
                revealed.insert(field.label)
            }
        }
    }

    private func copy(_ field: Item.Field) {
        // Security codes (CVV/CVC/CID) must never reach the clipboard.
        guard field.isCopyable else { return }
        Task {
            // Require Face ID before copying a sensitive value too.
            if field.sensitive {
                let ok = await model.revealAuthorized()
                if !ok { return }
            }
            UIPasteboard.general.string = field.value
            copied = field.label
            try? await Task.sleep(for: .seconds(2))
            copied = nil
        }
    }
}

private struct FieldRow: View {
    let field: Item.Field
    let isRevealed: Bool
    let onReveal: () -> Void
    let onHide: () -> Void
    let onCopy: () -> Void

    private var shown: String {
        if !field.sensitive || isRevealed { return field.value }
        return String(repeating: "•", count: max(4, min(field.value.count, 12)))
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(field.label).font(.caption).foregroundStyle(.secondary)
                Text(shown).font(.body.monospaced())
            }
            Spacer()
            if field.sensitive {
                Button(action: isRevealed ? onHide : onReveal) {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                }
                .buttonStyle(.borderless)
            }
            // Copy only for copyable fields. Security codes (CVV) show no copy affordance at all.
            if field.isCopyable {
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 2)
    }
}

