import Foundation
import LocalAuthentication

/// Thin wrapper over Face ID / Touch ID. In the simulator, enroll a face via
/// Features ▸ Face ID ▸ Enrolled, then use Matching/Non-Matching Face to test.
enum BiometricAuth {
    /// What biometry this device offers, for correct labelling ("Face ID" vs "Touch ID").
    private static func biometryType() -> LABiometryType {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return ctx.biometryType
    }

    static var name: String {
        switch biometryType() {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Biometrics"
        }
    }

    static var symbol: String {
        switch biometryType() {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        default: return "lock.shield"
        }
    }

    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = "Enter Passphrase"

        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No biometrics/passcode available (e.g. bare simulator) — allow through in dev.
            #if targetEnvironment(simulator)
            return true
            #else
            return false
            #endif
        }

        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}
