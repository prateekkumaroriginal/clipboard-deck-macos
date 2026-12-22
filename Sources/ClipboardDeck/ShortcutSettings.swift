import AppKit
import ClipboardDeckCore

/// User-chosen shortcuts, stored in UserDefaults.
@MainActor
final class ShortcutSettings: ObservableObject {
    @Published private(set) var values: [ShortcutActionID: KeyShortcut]
    var onChange: () -> Void = {}

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var values: [ShortcutActionID: KeyShortcut] = [:]
        for action in ShortcutAction.all {
            if let data = defaults.data(forKey: Self.key(action.id)),
               let shortcut = try? JSONDecoder().decode(KeyShortcut.self, from: data) {
                values[action.id] = shortcut
            } else {
                values[action.id] = action.defaultShortcut
            }
        }
        self.values = values
    }

    func shortcut(_ id: ShortcutActionID) -> KeyShortcut? {
        values[id]
    }

    func isDefault(_ id: ShortcutActionID) -> Bool {
        values[id] == ShortcutAction.action(id).defaultShortcut
    }

    var hasChanges: Bool {
        ShortcutAction.all.contains { !isDefault($0.id) }
    }

    func set(_ id: ShortcutActionID, _ shortcut: KeyShortcut) {
        values[id] = shortcut
        if shortcut == ShortcutAction.action(id).defaultShortcut {
            defaults.removeObject(forKey: Self.key(id))
        } else if let data = try? JSONEncoder().encode(shortcut) {
            defaults.set(data, forKey: Self.key(id))
        }
        onChange()
    }

    func reset(_ id: ShortcutActionID) {
        set(id, ShortcutAction.action(id).defaultShortcut)
    }

    func resetAll() {
        for action in ShortcutAction.all {
            reset(action.id)
        }
    }

    func matches(_ event: NSEvent, _ id: ShortcutActionID) -> Bool {
        guard let shortcut = values[id] else { return false }
        return shortcut.matches(
            keyCode: Int(event.keyCode),
            modifiers: KeyNames.modifiers(of: event)
        )
    }

    private static func key(_ id: ShortcutActionID) -> String {
        "shortcut.\(id.rawValue)"
    }
}

/// Converts key events into shortcut names.
enum KeyNames {
    private static let names: [Int: String] = [
        KeyCode.returnKey: "Return",
        KeyCode.keypadEnter: "Enter",
        KeyCode.tab: "Tab",
        KeyCode.space: "Space",
        KeyCode.delete: "⌫",
        KeyCode.forwardDelete: "⌦",
        KeyCode.escape: "Esc",
        114: "Help",
        115: "Home",
        119: "End",
        116: "Page Up",
        121: "Page Down",
        KeyCode.leftArrow: "←",
        KeyCode.rightArrow: "→",
        KeyCode.downArrow: "↓",
        KeyCode.upArrow: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18",
        80: "F19", 90: "F20",
    ]

    static func modifiers(of event: NSEvent) -> ShortcutModifiers {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers: ShortcutModifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        return modifiers
    }

    private static func baseCharacter(_ event: NSEvent) -> Unicode.Scalar? {
        (event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers)?
            .unicodeScalars.first
    }

    static func name(of event: NSEvent) -> String {
        if let name = names[Int(event.keyCode)] {
            return name
        }
        guard let scalar = baseCharacter(event),
              scalar.value >= 0x20, scalar.value != 0x7f,
              !(0xF700...0xF8FF).contains(scalar.value) else { return "" }
        return String(Character(scalar)).uppercased()
    }

    /// True for keys that type a character in a text field.
    static func isTypingKey(_ event: NSEvent) -> Bool {
        if names[Int(event.keyCode)] != nil {
            return Int(event.keyCode) == KeyCode.space
        }
        guard let scalar = baseCharacter(event) else { return false }
        return scalar.value >= 0x20 && scalar.value != 0x7f &&
            !(0xF700...0xF8FF).contains(scalar.value)
    }

    static func shortcut(from event: NSEvent) -> KeyShortcut {
        KeyShortcut(keyCode: Int(event.keyCode), modifiers: modifiers(of: event), key: name(of: event))
    }
}
