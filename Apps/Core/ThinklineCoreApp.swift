import AppKit
import SwiftUI
import TLDesign
import TLIPC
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
    private let noteFocus = NoteFocusSignal()
    private var socketServer: CoreSocketServer?
    private var commands: CoreCommands?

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

        let menu = NSMenu()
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
        menu.addItem(noteItem)
        menu.addItem(openItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
        item.menu = menu
        item.isVisible = true
        statusItem = item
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
            CoreLoginItem.registerIfNeeded()
        } catch {
            NSLog("Thinkline Core could not open the shared folder: \(error)")
        }
    }

    @objc private func newNote() {
        let noteWindow = noteWindow ?? makeNoteWindow()
        self.noteWindow = noteWindow
        if let hosting = noteWindow.contentView as? NSHostingView<NewNoteView> {
            hosting.rootView = NewNoteView(focus: noteFocus) { text in
                self.saveNote(text)
            }
        }
        Task { @MainActor in
            self.present(noteWindow)
        }
    }

    private func makeNoteWindow() -> NSWindow {
        let hosting = NSHostingView(
            rootView: NewNoteView(focus: noteFocus) { text in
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
        focusNoteField(in: window)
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
            // makeKeyAndOrderFront can clear the first responder. Focus again
            // after the window is key, including the second time New note opens.
            self.focusNoteField(in: window)
        }
    }

    /// SwiftUI `@FocusState` in `onAppear` runs when the root view is replaced,
    /// which is before this accessory app is active and the window is key.
    /// The text field only keeps the keyboard if it becomes first responder
    /// after that.
    private func focusNoteField(in window: NSWindow) {
        guard window === noteWindow, let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        if let field = editableTextField(in: content) {
            window.makeFirstResponder(field)
        }
        noteFocus.token += 1
    }

    private func editableTextField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable {
            return field
        }
        for subview in view.subviews {
            if let field = editableTextField(in: subview) {
                return field
            }
        }
        return nil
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
