import Foundation
import LocalAuthentication

/// Face ID (or the phone's passcode) before anything that changes the PC: update, restart, mode, photo processing,
/// back up now.
enum OwnerCheck {
    /// - Parameter reason: shown under Face ID and on the passcode screen ("تأكيد تحديث Immich").
    /// - Returns: true when the owner confirmed. A phone with no passcode at all has nothing to check, so it passes.
    static func confirm(_ reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "إلغاء"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return error?.code == LAError.Code.passcodeNotSet.rawValue
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}
