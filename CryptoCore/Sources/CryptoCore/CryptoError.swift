import Foundation

public enum CryptoError: Error, Equatable {
    case keyDerivationFailed(status: Int)
    case encryptionFailed
    case decryptionFailed
    case invalidKeyLength
    case corruptedEnvelope
    case noRecoveryPathMatched
}
