import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView().controlSize(.large)
            case .needsEnrollment:
                EnrollView()
            case .locked:
                UnlockView()
            case .unlocked:
                VaultListView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: phaseKey)
        .sheet(isPresented: Binding(
            get: { model.recoveryKeyToShow != nil },
            set: { if !$0 { model.recoveryKeyToShow = nil } }
        )) {
            if let key = model.recoveryKeyToShow {
                RecoveryKeyView(key: key)
            }
        }
    }

    private var phaseKey: Int {
        switch model.phase {
        case .loading: return 0
        case .needsEnrollment: return 1
        case .locked: return 2
        case .unlocked: return 3
        }
    }
}
