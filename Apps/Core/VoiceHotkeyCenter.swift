import Carbon
import Foundation
import TLCapture

/// A system-wide shortcut. RegisterEventHotKey works for this ad-hoc menu-bar app.
final class VoiceHotkeyCenter: @unchecked Sendable {
    var onPress: @MainActor () -> Void = {}
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    func register(_ shortcut: VoiceHotkey) {
        unregister()
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), hotKeyHandler, 1, &spec, pointer, &handler)
        var identity = EventHotKeyID(signature: OSType(0x544C_484B), id: 1)
        let status = RegisterEventHotKey(
            UInt32(shortcut.keyCode),
            carbonModifiers(shortcut),
            identity,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        if status != noErr {
            NSLog("Thinkline Core could not register the voice hotkey (\(status)).")
        }
    }

    func unregister() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        if let handler {
            RemoveEventHandler(handler)
            self.handler = nil
        }
    }

    fileprivate func pressed() {
        Task { @MainActor in
            self.onPress()
        }
    }

    private func carbonModifiers(_ shortcut: VoiceHotkey) -> UInt32 {
        var value: UInt32 = 0
        if shortcut.command { value |= UInt32(cmdKey) }
        if shortcut.option { value |= UInt32(optionKey) }
        if shortcut.control { value |= UInt32(controlKey) }
        if shortcut.shift { value |= UInt32(shiftKey) }
        return value
    }
}

private let hotKeyHandler: EventHandlerUPP = { _, _, userData in
    guard let userData else { return noErr }
    Unmanaged<VoiceHotkeyCenter>.fromOpaque(userData).takeUnretainedValue().pressed()
    return noErr
}
