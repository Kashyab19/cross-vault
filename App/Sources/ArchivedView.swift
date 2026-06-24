import SwiftUI
import VaultKit

/// Archived cards: hidden from the wallet but kept. Restore or permanently delete here.
struct ArchivedView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if model.archivedItems.isEmpty {
                    ContentUnavailableView("No archived cards", systemImage: "archivebox",
                                           description: Text("Swipe a card left and tap Archive to tuck it away here."))
                } else {
                    List {
                        ForEach(model.archivedItems) { item in
                            WalletCard(item: item, compact: true)
                                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                                .listRowBackground(Color.clear)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        Task { await model.delete(item) }
                                    } label: { Label("Delete", systemImage: "trash") }

                                    Button {
                                        Task { await model.unarchive(item) }
                                    } label: { Label("Restore", systemImage: "tray.and.arrow.up") }
                                    .tint(.blue)
                                }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Archived")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
