import AppKit
import Combine
import SwiftUI

@main
struct ClipboardDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView(store: appDelegate.store)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = ClipboardStore()

    private var clipboardMonitor: ClipboardMonitor?
    private var hotKeyManager: HotKeyManager?
    private var popupController: PopupPanelController?
    private var statusItem: NSStatusItem?
    private var pauseMenuItem: NSMenuItem?
    private var pauseCancellable: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let popupController = PopupPanelController(store: store)
        self.popupController = popupController

        let monitor = ClipboardMonitor(store: store)
        monitor.start()
        clipboardMonitor = monitor

        hotKeyManager = HotKeyManager { [weak self] in
            self?.popupController?.toggle()
        }
        configureStatusItem()
        pauseCancellable = store.$isPaused.sink { [weak self] isPaused in
            self?.pauseMenuItem?.title = isPaused
                ? "Resume Capture"
                : "Pause Capture"
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        clipboardMonitor?.stop()
        store.flush()
        clipboardMonitor = nil
        hotKeyManager = nil
        popupController = nil
        pauseCancellable = nil
        statusItem = nil
    }

    private func configureStatusItem() {
        let statusItem = NSStatusBar.system.statusItem(
            withLength: NSStatusItem.squareLength
        )
        statusItem.button?.image = NSImage(
            systemSymbolName: "clipboard",
            accessibilityDescription: "Clipboard Deck"
        )

        let menu = NSMenu()
        let openItem = NSMenuItem(
            title: "Open Clipboard Deck",
            action: #selector(openPopup),
            keyEquivalent: ""
        )
        openItem.target = self
        openItem.keyEquivalent = "v"
        openItem.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(openItem)

        let pauseItem = NSMenuItem(
            title: "Pause Capture",
            action: #selector(togglePause),
            keyEquivalent: ""
        )
        pauseItem.target = self
        menu.addItem(pauseItem)
        pauseMenuItem = pauseItem

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let accessItem = NSMenuItem(
            title: "Grant Paste Permission…",
            action: #selector(requestAccessibility),
            keyEquivalent: ""
        )
        accessItem.target = self
        menu.addItem(accessItem)

        menu.addItem(.separator())
        let quitItem = NSMenuItem(
            title: "Quit Clipboard Deck",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        self.statusItem = statusItem
    }

    @objc private func openPopup() {
        popupController?.open()
    }

    @objc private func togglePause() {
        store.isPaused.toggle()
    }

    @objc private func openSettings() {
        NSApp.sendAction(
            Selector(("showSettingsWindow:")),
            to: nil,
            from: nil
        )
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func requestAccessibility() {
        PasteController.requestAccessibilityPermission()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
