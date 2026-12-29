import AVFoundation
import AppKit
import Foundation
import Speech

enum VoicePermissions {
    static func microphone() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    static func speech() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    @MainActor
    static func explainMicrophoneDenied() {
        explain(
            title: String(localized: "voice.micDenied"),
            detail: String(localized: "voice.micDenied.detail")
        )
    }

    @MainActor
    static func explainSpeechDenied() {
        explain(
            title: String(localized: "voice.speechDenied"),
            detail: String(localized: "voice.speechDenied.detail")
        )
    }

    @MainActor
    private static func explain(title: String, detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: String(localized: "voice.openSettings"))
        alert.addButton(withTitle: String(localized: "voice.ok"))
        alert.buttons.first?.setAccessibilityLabel(String(localized: "voice.openSettings"))
        if alert.runModal() == .alertFirstButtonReturn {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy") {
                NSWorkspace.shared.open(url)
            }
        }
    }
}
