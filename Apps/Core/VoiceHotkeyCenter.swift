import Carbon
import Foundation
import TLCapture

/// Registers a Carbon hotkey so a voice note can start while another app is in front.
@MainActor
final class VoiceHotkeyCenter {
    var onPress: (() -> Void)?
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let hotKeyID = EventHotKeyID(signature: OSType(0x544C564E), id: 1) // TLVN

    func register(_ hotkey: VoiceHotkey) {
        unregister()
        installHandlerIfNeeded()
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            hotkey.keyCode,
            carbonModifiers(hotkey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr {
            hotKeyRef = ref
        } else {
            NSLog("Thinkline Core could not register the voice hotkey (\(status)).")
        }
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData else { return noErr }
                let center = Unmanaged<VoiceHotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
                var pressed = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &pressed
                )
                if pressed.id == 1 {
                    DispatchQueue.main.async {
                        center.onPress?()
                    }
                }
                return noErr
            },
            1,
            &spec,
            pointer,
            &handlerRef
        )
    }

    private func carbonModifiers(_ hotkey: VoiceHotkey) -> UInt32 {
        var modifiers: UInt32 = 0
        if hotkey.control { modifiers |= UInt32(controlKey) }
        if hotkey.option { modifiers |= UInt32(optionKey) }
        if hotkey.shift { modifiers |= UInt32(shiftKey) }
        if hotkey.command { modifiers |= UInt32(cmdKey) }
        return modifiers
    }
}
