import Carbon.HIToolbox
import ClipboardDeckCore
import Foundation

/// Registers the configurable "Open Clipboard Deck" shortcut system-wide.
final class HotKeyManager {
    private var eventHandler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr, hotKeyID.id == 1 else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async { manager.action() }
                return noErr
            },
            1,
            &eventSpec,
            userData,
            &eventHandler
        )
        if status != noErr {
            NSLog("Clipboard Deck could not install its shortcut handler: \(status)")
        }
    }

    /// Replaces the registered shortcut. Returns false if macOS refused it.
    @discardableResult
    func register(_ shortcut: KeyShortcut?) -> Bool {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        guard let shortcut else { return true }

        var modifiers: UInt32 = 0
        if shortcut.modifiers.contains(.command) { modifiers |= UInt32(cmdKey) }
        if shortcut.modifiers.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if shortcut.modifiers.contains(.option) { modifiers |= UInt32(optionKey) }
        if shortcut.modifiers.contains(.control) { modifiers |= UInt32(controlKey) }

        let identifier = EventHotKeyID(signature: fourCharacterCode("CLPD"), id: 1)
        let status = RegisterEventHotKey(
            UInt32(shortcut.keyCode),
            modifiers,
            identifier,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        if status != noErr {
            NSLog("Clipboard Deck could not register its shortcut: \(status)")
            return false
        }
        return true
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }
}

private func fourCharacterCode(_ string: String) -> FourCharCode {
    string.utf8.reduce(FourCharCode(0)) { ($0 << 8) + FourCharCode($1) }
}
