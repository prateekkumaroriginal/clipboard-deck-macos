import AppKit
import SwiftUI

@MainActor
final class PopupPanelController {
    private let store: ClipboardStore
    private let state = PopupState()
    private let panel: ClipboardPanel
    private var previousApplication: NSRunningApplication?
    private var resignObserver: NSObjectProtocol?

    init(store: ClipboardStore) {
        self.store = store
        panel = ClipboardPanel(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 580),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let rootView = ClipboardPopupView(
            store: store,
            state: state,
            onActivate: { [weak self] item, shouldPaste in
                self?.activate(item, shouldPaste: shouldPaste)
            }
        )
        .preferredColorScheme(.dark)
        panel.contentView = NSHostingView(rootView: rootView)
        panel.keyHandler = { [weak self] event in
            self?.handleKey(event) ?? false
        }

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.close()
            }
        }
    }

    deinit {
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
        }
    }

    var isVisible: Bool {
        panel.isVisible
    }

    func toggle() {
        isVisible ? close() : open()
    }

    func open() {
        let current = NSWorkspace.shared.frontmostApplication
        if current?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApplication = current
        }

        store.query = ""
        state.synchronize(with: store.visibleItems)
        positionPanel()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel.orderOut(nil)
    }

    private func positionPanel() {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouseLocation) }
            ?? NSScreen.main
        guard let visibleFrame = screen?.visibleFrame else {
            panel.center()
            return
        }

        let x = visibleFrame.midX - panel.frame.width / 2
        let y = visibleFrame.midY - panel.frame.height / 2 + 40
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func activate(_ item: HistoryItem, shouldPaste: Bool) {
        store.promote(item)
        if shouldPaste {
            PasteController.paste(
                item.text,
                into: previousApplication,
                completion: { [weak self] in self?.close() }
            )
        } else {
            PasteController.copy(item.text)
            close()
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let items = store.visibleItems
        switch event.keyCode {
        case 53:
            close()
            return true
        case 125:
            state.move(by: 1, through: items)
            return true
        case 126:
            state.move(by: -1, through: items)
            return true
        case 36, 76:
            if let item = state.selectedItem(in: items) {
                activate(item, shouldPaste: !event.modifierFlags.contains(.shift))
            }
            return true
        case 117:
            if let item = state.selectedItem(in: items) {
                store.remove(item.id)
                state.synchronize(with: store.visibleItems)
            }
            return true
        default:
            if event.modifierFlags.contains(.control),
               event.charactersIgnoringModifiers?.lowercased() == "p",
               let item = state.selectedItem(in: items) {
                store.togglePin(item.id)
                state.synchronize(with: store.visibleItems)
                return true
            }
            return false
        }
    }
}

private final class ClipboardPanel: NSPanel {
    var keyHandler: ((NSEvent) -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, keyHandler?(event) == true {
            return
        }
        super.sendEvent(event)
    }
}
