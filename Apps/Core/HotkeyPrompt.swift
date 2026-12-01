import AppKit
import TLCapture

/// Asks for the next shortcut. A bare key is ignored, so typing is not captured by accident.
@MainActor
final class HotkeyPrompt: NSObject {
    private var window: NSWindow?
    private var monitor: Any?
    private var onCapture: ((VoiceHotkey) -> Void)?

    func show(present: (NSWindow) -> Void, onCapture: @escaping (VoiceHotkey) -> Void) {
        self.onCapture = onCapture
        let label = NSTextField(wrappingLabelWithString: String(localized: "voice.hotkeyPrompt"))
        label.frame = NSRect(x: 20, y: 20, width: 380, height: 64)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 110),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "menu.voiceHotkey")
        window.contentView = label
        window.isReleasedWhenClosed = false
        window.delegate = self
        self.window = window
        installMonitor()
        present(window)
    }

    private func installMonitor() {
        removeMonitor()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                self?.takeShortcut(event) ?? event
            }
        }
    }

    private func takeShortcut(_ event: NSEvent) -> NSEvent? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let modified = flags.contains(.command) || flags.contains(.option)
            || flags.contains(.control) || flags.contains(.shift)
        guard modified, let characters = event.charactersIgnoringModifiers, !characters.isEmpty else {
            return event
        }
        let shortcut = VoiceHotkey(
            keyCode: event.keyCode,
            command: flags.contains(.command),
            option: flags.contains(.option),
            control: flags.contains(.control),
            shift: flags.contains(.shift)
        )
        let callback = onCapture
        close()
        callback?(shortcut)
        return nil
    }

    private func close() {
        removeMonitor()
        window?.close()
        window = nil
        onCapture = nil
    }

    private func removeMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

extension HotkeyPrompt: NSWindowDelegate {
    nonisolated func windowWillClose(_ notification: Notification) {
        Task { @MainActor in
            self.removeMonitor()
        }
    }
}
