import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("autoLockOnExit") private var autoLockOnExit = true
    @AppStorage("walletViewMode") private var defaultView: WalletViewMode = .list
    @State private var showEraseConfirm = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        if let sha = Bundle.main.infoDictionary?["GitSHA"] as? String, !sha.isEmpty {
            return "\(v) (\(b)) · \(sha)"
        }
        return "\(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("\(BiometricAuth.name) protects every reveal", systemImage: BiometricAuth.symbol)
                        .foregroundStyle(.secondary)

                    Toggle(isOn: $autoLockOnExit) {
                        Label("Lock when I leave the app", systemImage: "lock.rotation")
                    }

                    Button {
                        dismiss(); model.lock()
                    } label: {
                        Label("Lock now", systemImage: "lock.fill")
                    }
                } header: {
                    Text("Security")
                } footer: {
                    Text("Sensitive values and photos are decrypted one at a time, only behind \(BiometricAuth.name). Auto-lock re-secures the vault whenever Cross Vault goes to the background.")
                }

                Section {
                    Picker(selection: $defaultView) {
                        ForEach(WalletViewMode.allCases, id: \.self) { mode in
                            Label(mode.title, systemImage: mode.icon).tag(mode)
                        }
                    } label: {
                        Label("Default view", systemImage: defaultView.icon)
                    }
                } header: {
                    Text("Display")
                } footer: {
                    Text("How items appear on your home screen. You can still switch anytime with the view button at the top.")
                }

                Section {
                    LabeledContent {
                        Text("On-device").foregroundStyle(.green)
                    } label: {
                        Label("Encryption", systemImage: "checkmark.shield.fill")
                    }
                    LabeledContent {
                        Text(version).foregroundStyle(.secondary)
                    } label: {
                        Label("Version", systemImage: "number")
                    }
                    LabeledContent {
                        Text("Kashyab").foregroundStyle(.secondary)
                    } label: {
                        Label("Made by", systemImage: "hammer")
                    }
                } header: {
                    Text("About")
                } footer: {
                    Text("Your data is encrypted on this device. Only you hold the key — we can never see it, and it can't be reset.")
                }

                Section {
                    Button(role: .destructive) {
                        showEraseConfirm = true
                    } label: {
                        Label("Erase All Data", systemImage: "trash")
                    }
                } footer: {
                    Text("Permanently deletes every card and your passphrase from this device. This can't be undone.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Erase everything?", isPresented: $showEraseConfirm, titleVisibility: .visible) {
                Button("Erase All Data", role: .destructive) {
                    dismiss()
                    Task { await model.eraseAllData() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes all cards and your passphrase. You'll start fresh.")
            }
        }
    }
}
