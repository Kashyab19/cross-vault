import SwiftUI

@main
struct CrossVaultApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("autoLockOnExit") private var autoLockOnExit = true

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .task { await model.bootstrap() }
                .onChange(of: scenePhase) { _, phase in
                    // Re-secure the vault when the app is sent to the background.
                    if phase == .background && autoLockOnExit { model.lock() }
                }
        }
    }
}
