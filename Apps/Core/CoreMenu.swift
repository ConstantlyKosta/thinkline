import AppKit
import TLCapture
import TLSpeech

@MainActor
enum CoreMenu {
    struct State {
        var recording: Bool
        var hotkey: VoiceHotkey
        var choice: SpeechLanguageChoice
    }

    static func build(state: State, target: AnyObject) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("menu.newNote", action: #selector(CoreAppDelegate.newNote), equivalent: "n", target: target))
        let voiceKey = state.recording ? "menu.voiceStop" : "menu.voiceStart"
        menu.addItem(item(voiceKey, action: #selector(CoreAppDelegate.toggleVoice), equivalent: "", target: target))
        let hotkey = item("menu.voiceHotkey", action: #selector(CoreAppDelegate.chooseHotkey), equivalent: "", target: target)
        hotkey.title = "\(String(localized: "menu.voiceHotkey")) \(state.hotkey.symbols)"
        menu.addItem(hotkey)
        menu.addItem(languageMenu(choice: state.choice, target: target))
        menu.addItem(item("menu.openWindow", action: #selector(CoreAppDelegate.openMainWindow), equivalent: "o", target: target))
        menu.addItem(.separator())
        menu.addItem(item("menu.quit", action: #selector(CoreAppDelegate.quit), equivalent: "q", target: target))
        return menu
    }

    private static func languageMenu(choice: SpeechLanguageChoice, target: AnyObject) -> NSMenuItem {
        let root = NSMenuItem(title: String(localized: "menu.speechLanguage"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for option in SpeechLanguageChoice.allCases {
            let child = NSMenuItem(
                title: String(localized: String.LocalizationValue(stringLiteral: "menu.speech.\(option.rawValue)")),
                action: #selector(CoreAppDelegate.setSpeechLanguage(_:)),
                keyEquivalent: ""
            )
            child.target = target
            child.representedObject = option.rawValue
            child.state = option == choice ? .on : .off
            submenu.addItem(child)
        }
        root.submenu = submenu
        return root
    }

    private static func item(_ key: String, action: Selector, equivalent: String, target: AnyObject) -> NSMenuItem {
        let item = NSMenuItem(
            title: String(localized: String.LocalizationValue(stringLiteral: key)),
            action: action,
            keyEquivalent: equivalent
        )
        item.target = target
        return item
    }
}
