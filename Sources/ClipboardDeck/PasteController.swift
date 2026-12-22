import AppKit
import ApplicationServices

/// Returns focus to the previous app and sends ⌘V once it is frontmost.
@MainActor
enum PasteController {
    private static let pasteDelay: TimeInterval = 0.09
    private static let focusRetries = 5
    private static var pasteTimer: Timer?

    static var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        requestAccessibilityPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func activate(_ application: NSRunningApplication?) {
        guard let application, !application.isTerminated else { return }
        if #available(macOS 14.0, *) {
            application.activate()
        } else {
            application.activate(options: [.activateIgnoringOtherApps])
        }
    }

    /// Waits briefly for `target` to regain focus, then pastes into it.
    /// Falls back to a "Copied" notice when focus is uncertain.
    static func schedulePaste(into target: NSRunningApplication?) {
        pasteTimer?.invalidate()
        guard hasAccessibilityPermission else {
            presentAccessibilityPermissionAlert()
            return
        }

        var attempts = 0
        let timer = Timer(timeInterval: pasteDelay, repeats: true) { timer in
            DispatchQueue.main.async {
                let frontmost = NSWorkspace.shared.frontmostApplication
                if let target, frontmost?.processIdentifier == target.processIdentifier {
                    timer.invalidate()
                    sendPasteShortcut()
                    return
                }
                attempts += 1
                if target != nil && attempts < focusRetries {
                    return
                }
                timer.invalidate()
                Toast.show("Copied. Press ⌘V to paste.")
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pasteTimer = timer
    }

    private static func sendPasteShortcut() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyV: CGKeyCode = 9
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: false)
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        guard let keyDown, let keyUp else {
            Toast.show("Copied. Press ⌘V to paste.")
            return
        }
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private static func presentAccessibilityPermissionAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Paste Permission Required"
        alert.informativeText = """
        The selected item was copied. To paste it automatically, allow \
        Clipboard Deck to control your Mac in Accessibility settings.
        """
        alert.addButton(withTitle: "Open Accessibility Settings")
        alert.addButton(withTitle: "Not Now")
        if alert.runModal() == .alertFirstButtonReturn {
            openAccessibilitySettings()
        }
    }
}

/// A brief notice near the top of the active screen.
@MainActor
enum Toast {
    private static var window: NSPanel?
    private static var hideWork: DispatchWorkItem?

    static func show(_ message: String) {
        hideWork?.cancel()
        window?.orderOut(nil)

        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = NSColor(hex: 0xf2f2f6)
        label.sizeToFit()

        let size = NSSize(width: label.frame.width + 28, height: label.frame.height + 18)
        let background = NSView(frame: NSRect(origin: .zero, size: size))
        background.wantsLayer = true
        background.layer?.backgroundColor = NSColor(hex: 0x2b2e37).cgColor
        background.layer?.cornerRadius = 9
        label.frame.origin = NSPoint(x: 14, y: 9)
        background.addSubview(label)

        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let panel = NSPanel(
            contentRect: NSRect(
                x: visible.midX - size.width / 2,
                y: visible.maxY - size.height - 24,
                width: size.width,
                height: size.height
            ),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = background
        panel.orderFrontRegardless()
        window = panel

        let work = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.2
                panel.animator().alphaValue = 0
            }, completionHandler: {
                panel.orderOut(nil)
            })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6, execute: work)
    }
}
