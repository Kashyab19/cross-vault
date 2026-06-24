import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("autoLockOnExit") private var autoLockOnExit = true
    @State private var biometricEnabled = false
    @State private var showEraseConfirm = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: $biometricEnabled) {
                        Label("Unlock with \(BiometricAuth.name)", systemImage: BiometricAuth.symbol)
                    }
                    .onChange(of: biometricEnabled) { _, on in
                        Task { await model.setBiometricUnlock(on) }
                    }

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
                    Text("Auto-lock re-secures the vault whenever Cross Vault goes to the background.")
                }

                Section {
                    LabeledContent {
                        Text("End-to-end").foregroundStyle(.green)
                    } label: {
                        Label("Encryption", systemImage: "checkmark.shield.fill")
                    }
                    LabeledContent {
                        Text(version).foregroundStyle(.secondary)
                    } label: {
                        Label("Version", systemImage: "number")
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
            .onAppear { biometricEnabled = model.canUseBiometricUnlock }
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
