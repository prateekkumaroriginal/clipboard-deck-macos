import AppKit
import ClipboardDeckCore
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var library: ClipboardLibrary!
    private var shortcuts: ShortcutSettings!
    private var deck: Deck!
    private var monitor: ClipboardMonitor?
    private var screenshotWatcher: ScreenshotWatcher?
    private var hotKey: HotKeyManager?
    private var statusItem: NSStatusItem?
    private var pauseMenuItem: NSMenuItem?
    private var cancellables = Set<AnyCancellable>()
    private var lockObservers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditMenu()

        library = ClipboardLibrary()
        shortcuts = ShortcutSettings()
        deck = Deck(library: library, shortcuts: shortcuts)

        let monitor = ClipboardMonitor(library: library)
        monitor.start()
        self.monitor = monitor

        let screenshots = ScreenshotWatcher(library: library, monitor: monitor)
        screenshots.start()
        screenshotWatcher = screenshots

        hotKey = HotKeyManager { [weak self] in
            MainActor.assumeIsolated { self?.deck.shortcutPressed() }
        }
        registerHotKey()
        shortcuts.onChange = { [weak self] in self?.registerHotKey() }
        // Free the global shortcut while recording, so it can be pressed.
        deck.$recorder
            .map { $0 != nil }
            .removeDuplicates()
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.registerHotKey() }
            }
            .store(in: &cancellables)

        configureStatusItem()
        library.$isPaused
            .sink { [weak self] paused in
                self?.pauseMenuItem?.title = paused ? "Resume Capture" : "Pause Capture"
            }
            .store(in: &cancellables)

        let center = DistributedNotificationCenter.default()
        lockObservers.append(center.addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.monitor?.isScreenLocked = true
                self?.deck.screenLocked()
            }
        })
        lockObservers.append(center.addObserver(
            forName: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.monitor?.isScreenLocked = false }
        })

        // Development flags for opening a view directly.
        let arguments = CommandLine.arguments
        if arguments.contains("--settings") || arguments.contains("--recorder") {
            deck.open(settings: true)
            if arguments.contains("--recorder") {
                deck.openRecorder(ShortcutAction.action(.pin))
            }
        } else if arguments.contains("--help-guide") {
            deck.open()
            deck.setHelpVisible(true)
        } else if arguments.contains("--recycle-bin") {
            deck.open()
            deck.toggleTrash()
        } else if arguments.contains("--open") {
            deck.open()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor?.stop()
        screenshotWatcher?.stop()
        library?.flush()
    }

    private func registerHotKey() {
        let recording = deck?.recorder != nil
        hotKey?.register(recording ? nil : shortcuts.shortcut(.open))
    }

    /// Accessory apps have no visible menu bar, but its key equivalents
    /// still provide cut, copy, paste, and undo in text fields.
    private func installEditMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu(title: "Clipboard Deck")
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        mainMenu.addItem(editItem)
        NSApp.mainMenu = mainMenu
    }

    private func configureStatusItem() {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(
            systemSymbolName: "list.clipboard",
            accessibilityDescription: "Clipboard Deck"
        ) ?? NSImage(systemSymbolName: "clipboard", accessibilityDescription: "Clipboard Deck")

        let menu = NSMenu()
        menu.addItem(item("Open Clipboard Deck", #selector(openDeck)))
        let pauseItem = item("Pause Capture", #selector(togglePause))
        menu.addItem(pauseItem)
        pauseMenuItem = pauseItem
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(item("Quit Clipboard Deck", #selector(quit), key: "q"))
        statusItem.menu = menu
        self.statusItem = statusItem
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func openDeck() {
        deck.open()
    }

    @objc private func togglePause() {
        library.isPaused.toggle()
    }

    @objc private func openSettings() {
        deck.open(settings: true)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
