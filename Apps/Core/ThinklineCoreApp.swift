import AppKit
import SwiftUI
import TLDesign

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

    func applicationDidFinishLaunching(_ notification: Notification) {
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
        menu.addItem(openItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
        item.menu = menu
        item.isVisible = true
        statusItem = item
    }

    @objc private func openMainWindow() {
        let mainWindow = window ?? makeWindow()
        window = mainWindow
        NSApp.activate()
        mainWindow.makeKeyAndOrderFront(nil)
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
        window.center()
        return window
    }
}
