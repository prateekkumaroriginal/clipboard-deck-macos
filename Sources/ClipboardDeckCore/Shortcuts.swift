import Foundation

public struct ShortcutModifiers: OptionSet, Codable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let control = ShortcutModifiers(rawValue: 1 << 0)
    public static let option = ShortcutModifiers(rawValue: 1 << 1)
    public static let shift = ShortcutModifiers(rawValue: 1 << 2)
    public static let command = ShortcutModifiers(rawValue: 1 << 3)

    /// Modifier glyphs in the order macOS menus show them.
    public var symbols: [String] {
        var symbols: [String] = []
        if contains(.control) { symbols.append("⌃") }
        if contains(.option) { symbols.append("⌥") }
        if contains(.shift) { symbols.append("⇧") }
        if contains(.command) { symbols.append("⌘") }
        return symbols
    }
}

/// macOS virtual key codes Clipboard Deck reserves or uses by default.
public enum KeyCode {
    public static let returnKey = 36
    public static let keypadEnter = 76
    public static let tab = 48
    public static let space = 49
    public static let delete = 51
    public static let escape = 53
    public static let forwardDelete = 117
    public static let f2 = 120
    public static let leftArrow = 123
    public static let rightArrow = 124
    public static let downArrow = 125
    public static let upArrow = 126
    public static let n = 45
    public static let p = 35
    public static let v = 9

    /// Treats the keypad Enter key as Return.
    public static func normalized(_ keyCode: Int) -> Int {
        keyCode == keypadEnter ? returnKey : keyCode
    }

    public static func isReturn(_ keyCode: Int) -> Bool {
        normalized(keyCode) == returnKey
    }
}

public struct KeyShortcut: Codable, Equatable {
    public var keyCode: Int
    public var modifiers: ShortcutModifiers
    /// Display name of the key, such as "V", "Return", or "F5".
    public var key: String

    public init(keyCode: Int, modifiers: ShortcutModifiers, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    /// Key-cap labels: modifier glyphs followed by the key name.
    public var tokens: [String] {
        modifiers.symbols + (key.isEmpty ? [] : [key])
    }

    public func matches(keyCode: Int, modifiers: ShortcutModifiers) -> Bool {
        KeyCode.normalized(keyCode) == KeyCode.normalized(self.keyCode) &&
            modifiers == self.modifiers
    }

    public func sameKeys(as other: KeyShortcut) -> Bool {
        other.matches(keyCode: keyCode, modifiers: modifiers)
    }
}

public enum ShortcutActionID: String, CaseIterable, Codable {
    case open
    case copy
    case pin
    case nickname
}

public struct ShortcutAction: Equatable {
    public let id: ShortcutActionID
    public let title: String
    public let subtitle: String
    public let isGlobal: Bool
    public let defaultShortcut: KeyShortcut

    public static let all: [ShortcutAction] = [
        ShortcutAction(
            id: .open,
            title: "Open Clipboard Deck",
            subtitle: "Works from anywhere",
            isGlobal: true,
            defaultShortcut: KeyShortcut(
                keyCode: KeyCode.v,
                modifiers: [.command, .shift],
                key: "V"
            )
        ),
        ShortcutAction(
            id: .copy,
            title: "Copy without pasting",
            subtitle: "Leaves the selected item on the clipboard",
            isGlobal: false,
            defaultShortcut: KeyShortcut(
                keyCode: KeyCode.returnKey,
                modifiers: [.shift],
                key: "Return"
            )
        ),
        ShortcutAction(
            id: .pin,
            title: "Pin or unpin item",
            subtitle: "Keeps frequently used items nearby",
            isGlobal: false,
            defaultShortcut: KeyShortcut(
                keyCode: KeyCode.p,
                modifiers: [.command],
                key: "P"
            )
        ),
        ShortcutAction(
            id: .nickname,
            title: "Add or edit nickname",
            subtitle: "Makes an item easier to search",
            isGlobal: false,
            defaultShortcut: KeyShortcut(
                keyCode: KeyCode.n,
                modifiers: [.command],
                key: "N"
            )
        ),
    ]

    public static func action(_ id: ShortcutActionID) -> ShortcutAction {
        all.first { $0.id == id }!
    }
}

public enum ShortcutRules {
    public static let prompt = "Press the keys you want to use together"

    /// Validates a key combination recorded for `action`.
    /// Returns an error message, or nil when the shortcut can be set.
    public static func validate(
        _ shortcut: KeyShortcut,
        isTypingKey: Bool,
        for action: ShortcutActionID,
        current: [ShortcutActionID: KeyShortcut]
    ) -> String? {
        let keyCode = KeyCode.normalized(shortcut.keyCode)
        let modifiers = shortcut.modifiers

        if keyCode == KeyCode.upArrow || keyCode == KeyCode.downArrow {
            return "Arrow navigation and Escape stay available."
        }
        if isTypingKey && modifiers.subtracting(.shift).isEmpty {
            return "Use ⌘, ⌃, or ⌥ with typing keys."
        }
        if shortcut.key.isEmpty {
            return "That key cannot be used as a shortcut."
        }

        var conflict: String?
        if modifiers.isEmpty && keyCode == KeyCode.returnKey {
            conflict = "Paste selected item"
        } else if modifiers.isEmpty && keyCode == KeyCode.forwardDelete {
            conflict = "Move to Recycle Bin"
        } else if modifiers.isEmpty && keyCode == KeyCode.f2 {
            conflict = "Edit selected text"
        } else {
            conflict = ShortcutAction.all.first { other in
                other.id != action &&
                    current[other.id].map { $0.sameKeys(as: shortcut) } == true
            }?.title
        }
        return conflict.map { "Already used for “\($0)”." }
    }
}
