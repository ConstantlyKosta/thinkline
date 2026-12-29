import AppKit
import TLCapture

/// Asks the owner to press a new shortcut that includes a modifier.
@MainActor
enum HotkeyPrompt {
    static func capture() -> VoiceHotkey? {
        let alert = NSAlert()
        alert.messageText = String(localized: "voice.hotkey.title")
        alert.informativeText = String(localized: "voice.hotkey.detail")
        alert.addButton(withTitle: String(localized: "voice.ok"))
        alert.addButton(withTitle: String(localized: "voice.cancel"))
        alert.buttons.first?.setAccessibilityLabel(String(localized: "voice.ok"))

        var captured: VoiceHotkey?
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let hotkey = VoiceHotkey(
                keyCode: UInt32(event.keyCode),
                control: event.modifierFlags.contains(.control),
                option: event.modifierFlags.contains(.option),
                shift: event.modifierFlags.contains(.shift),
                command: event.modifierFlags.contains(.command)
            )
            if hotkey.hasModifier {
                captured = hotkey
                NSApp.stopModal()
            }
            return nil
        }
        _ = alert.runModal()
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        return captured
    }
}
