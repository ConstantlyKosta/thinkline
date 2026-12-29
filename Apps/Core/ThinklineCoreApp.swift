import AppKit
import SwiftUI
import TLDesign
import TLIPC
import TLSpeech
import TLStore

@main
struct ThinklineCoreApp: App {
    @NSApplicationDelegateAdaptor(CoreAppDelegate.self) private var appDelegate

    var body: some Scene {
        // SwiftUI needs a scene. It stays closed so launch shows only the menu-bar icon.
        WindowGroup {
            PlaceholderScreen(
                title: String(localized: "app.name"),
                message: String(localized: "placeholder.body")
            )
        }
        .defaultLaunchBehavior(.suppressed)
    }
}

/// Menu-bar icon for Core.
///
/// SwiftUI `MenuBarExtra` did not appear when this app is an agent (no Dock icon)
/// and also has a window scene. A normal status item does.
@MainActor
final class CoreAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var window: NSWindow?
    private var noteWindow: NSWindow?
    private var recordingWindow: NSWindow?
    private var socketServer: CoreSocketServer?
    private var commands: CoreCommands?
    private var voice: VoiceNoteController?
    private var voiceItem: NSMenuItem?
    private var languageMenu: NSMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        startSharedFolder()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let title = String(localized: "app.name")
        if let button = item.button {
            if let image = NSImage(
                systemSymbolName: "brain.head.profile",
                accessibilityDescription: title
            ) {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "TL"
            }
            button.toolTip = title
        }

        item.menu = makeMenu()
        item.isVisible = true
        statusItem = item
        refreshVoiceMenu()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let voiceItem = NSMenuItem(
            title: String(localized: "menu.startVoice"),
            action: #selector(toggleVoice),
            keyEquivalent: ""
        )
        voiceItem.target = self
        voiceItem.setAccessibilityLabel(String(localized: "menu.startVoice"))
        self.voiceItem = voiceItem
        let hotkeyItem = NSMenuItem(
            title: String(localized: "menu.voiceHotkey"),
            action: #selector(chooseHotkey),
            keyEquivalent: ""
        )
        hotkeyItem.target = self
        let languageItem = NSMenuItem(
            title: String(localized: "menu.speechLanguage"),
            action: nil,
            keyEquivalent: ""
        )
        let languageMenu = NSMenu()
        for choice in SpeechLanguageChoice.allCases {
            let item = NSMenuItem(
                title: languageTitle(choice),
                action: #selector(chooseLanguage(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = choice.rawValue
            languageMenu.addItem(item)
        }
        languageItem.submenu = languageMenu
        self.languageMenu = languageMenu
        let noteItem = NSMenuItem(
            title: String(localized: "menu.newNote"),
            action: #selector(newNote),
            keyEquivalent: "n"
        )
        noteItem.target = self
        let openItem = NSMenuItem(
            title: String(localized: "menu.openWindow"),
            action: #selector(openMainWindow),
            keyEquivalent: "o"
        )
        openItem.target = self
        let quitItem = NSMenuItem(
            title: String(localized: "menu.quit"),
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(voiceItem)
        menu.addItem(hotkeyItem)
        menu.addItem(languageItem)
        menu.addItem(noteItem)
        menu.addItem(openItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
        return menu
    }

    private func languageTitle(_ choice: SpeechLanguageChoice) -> String {
        switch choice {
        case .automatic:
            return String(localized: "menu.language.automatic")
        case .english:
            return String(localized: "menu.language.english")
        case .russian:
            return String(localized: "menu.language.russian")
        case .hebrew:
            return String(localized: "menu.language.hebrew")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        socketServer?.stop()
    }

    /// Opens the database, writes the sample record, then listens for the other apps.
    private func startSharedFolder() {
        let directory = ThinklinePaths.dataDirectory()
        do {
            try SampleRecordStore.save(.hello, in: directory)
            let store = try ThinklineStore.open(at: directory, role: .writer)
            let commands = CoreCommands(store: store, directory: directory)
            let server = CoreSocketServer(directory: directory) { request in
                commands.handle(request)
            }
            try server.start()
            self.commands = commands
            socketServer = server
            voice = VoiceNoteController(
                commands: commands,
                directory: directory,
                server: server
            ) { [weak self] in
                self?.refreshVoiceMenu()
            }
            refreshVoiceMenu()
            CoreLoginItem.registerIfNeeded()
        } catch {
            NSLog("Thinkline Core could not open the shared folder: \(error)")
        }
    }

    @objc private func toggleVoice() {
        voice?.toggle()
    }

    @objc private func chooseHotkey() {
        Task { @MainActor in
            guard let voice, let shortcut = HotkeyPrompt.capture() else { return }
            voice.updateHotkey(shortcut)
        }
    }

    @objc private func chooseLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let choice = SpeechLanguageChoice(rawValue: raw)
        else {
            return
        }
        voice?.updateChoice(choice)
    }

    private func refreshVoiceMenu() {
        let recording = voice?.isRecording == true
        let start = String(localized: "menu.startVoice")
        let stop = String(localized: "menu.stopVoice")
        voiceItem?.title = recording ? stop : start
        voiceItem?.setAccessibilityLabel(recording ? stop : start)
        if let hotkey = voice?.voiceHotkey {
            voiceItem?.toolTip = hotkey.displayName
        }
        if let choice = voice?.speechChoice {
            for item in languageMenu?.items ?? [] {
                item.state = (item.representedObject as? String) == choice.rawValue ? .on : .off
            }
        }
        if recording {
            showRecordingWindow()
        } else {
            recordingWindow?.orderOut(nil)
        }
    }

    private func showRecordingWindow() {
        let window = recordingWindow ?? RecordingWindowFactory.make { [weak self] in
            self?.voice?.toggle()
        }
        recordingWindow = window
        present(window)
    }

    @objc private func newNote() {
        let noteWindow = noteWindow ?? makeNoteWindow()
        self.noteWindow = noteWindow
        Task { @MainActor in
            self.present(noteWindow)
        }
    }

    private func makeNoteWindow() -> NSWindow {
        let hosting = NSHostingView(
            rootView: NewNoteView { text in
                self.saveNote(text)
            }
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 140),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "note.title")
        window.contentView = hosting
        window.setContentSize(NSSize(width: 460, height: 140))
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.center()
        return window
    }

    private func saveNote(_ text: String) {
        guard let commands else {
            NSLog("Thinkline Core has no database, so the note was not saved.")
            return
        }
        do {
            let change = try commands.createNote(text, language: commands.interfaceLanguage())
            socketServer?.notify(change)
            noteWindow?.close()
        } catch {
            NSLog("Thinkline Core could not save the note: \(error)")
        }
    }

    @objc private func openMainWindow() {
        let mainWindow = window ?? makeWindow()
        window = mainWindow
        // The status menu is still open here. A window ordered front during
        // that click is dropped when the menu closes, so show it on the next turn.
        Task { @MainActor in
            self.present(mainWindow)
        }
    }

    /// Bring the placeholder in front and give it the keyboard.
    ///
    /// Core is an `LSUIElement` app, so it is not the active app when this menu
    /// item runs. `NSApp.activate()` only asks, and macOS 27 leaves the app in
    /// the background, which hides the new window behind whatever was in front.
    /// `activate(ignoringOtherApps:)` still brings an accessory app forward.
    /// The window is lifted above other apps until that activation lands.
    private func present(_ window: NSWindow) {
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        if !window.isVisible {
            window.center()
        }
        window.level = .floating
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard window.isVisible else { return }
            if NSApp.isActive {
                window.level = .normal
                window.makeKeyAndOrderFront(nil)
            } else {
                NSApp.activate(ignoringOtherApps: true)
                window.orderFrontRegardless()
                window.makeKey()
            }
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingView(
            rootView: PlaceholderScreen(
                title: String(localized: "app.name"),
                message: String(localized: "placeholder.body")
            )
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 480),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "app.name")
        window.contentView = hosting
        window.setContentSize(NSSize(width: 720, height: 480))
        window.minSize = NSSize(width: 480, height: 320)
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.center()
        return window
    }
}
