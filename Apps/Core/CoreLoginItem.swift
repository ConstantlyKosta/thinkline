import Foundation
import ServiceManagement

/// Registers Core to open at login.
///
/// `SMAppService.mainApp` is the app itself, not an embedded helper, so it does
/// not need a Developer ID. macOS may still ask the owner to allow it in
/// System Settings. A bundled login-item helper would need that signature.
enum CoreLoginItem {
    static func registerIfNeeded() {
        let service = SMAppService.mainApp
        switch service.status {
        case .enabled, .requiresApproval:
            return
        case .notRegistered, .notFound:
            do {
                try service.register()
            } catch {
                NSLog(
                    "Thinkline Core could not register as a login item: \(error). Add Thinkline Core in System Settings > General > Login Items."
                )
            }
        @unknown default:
            return
        }
    }
}
