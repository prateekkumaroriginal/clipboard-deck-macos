import AppKit
import ApplicationServices

enum PasteController {
    static var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        let options = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true,
        ] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    static func paste(
        _ text: String,
        into application: NSRunningApplication?,
        completion: @escaping () -> Void
    ) {
        copy(text)
        completion()

        guard let application else { return }
        application.activate(options: [.activateIgnoringOtherApps])
        guard hasAccessibilityPermission else {
            NSSound.beep()
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            let source = CGEventSource(stateID: .hidSystemState)
            let keyCodeV: CGKeyCode = 9
            let keyDown = CGEvent(
                keyboardEventSource: source,
                virtualKey: keyCodeV,
                keyDown: true
            )
            let keyUp = CGEvent(
                keyboardEventSource: source,
                virtualKey: keyCodeV,
                keyDown: false
            )
            keyDown?.flags = .maskCommand
            keyUp?.flags = .maskCommand
            keyDown?.post(tap: .cghidEventTap)
            keyUp?.post(tap: .cghidEventTap)
        }
    }
}
