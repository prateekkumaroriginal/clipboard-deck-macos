# Clipboard Deck for macOS

A native, keyboard-first clipboard history popup for macOS 13 and later. It
reuses the interaction model of Clipboard Deck for GNOME while using AppKit,
SwiftUI, and the system pasteboard APIs.

## Behavior

- Press `⌘⇧V` or use the menu-bar clipboard icon to open the popup.
- Type to search up to 200 recent text entries.
- Use `↑` and `↓` to navigate.
- Press `Return` to copy and paste into the previously focused app.
- Press `Shift+Return` to copy without automatic paste.
- Press `Control+P` to pin or unpin.
- Press forward `Delete` (`Fn+Delete` on compact keyboards) to remove the
  selected entry; normal `Delete` continues editing the search field.
- Press `Escape` or click outside the popup to close it.
- Pause capture from the header or menu-bar menu.
- Optionally launch automatically at login from Settings.

The popup uses an outlined pin for unpinned entries and a filled pin for pinned
entries. Pin backgrounds appear only on hover, clickable controls use the
pointing-hand cursor, and the native search field supplies a blinking caret.

## Privacy

Clipboard Deck reads text from the general macOS pasteboard and stores it
locally as plaintext. It does not contain networking code and never transmits
clipboard contents.

History is stored at:

```text
~/Library/Application Support/Clipboard Deck/history.json
```

The directory is set to mode `0700` and the history file to `0600`. Clipboard
history may contain passwords, tokens, or other sensitive data; pause capture
before handling sensitive text. Entries longer than 20,000 characters are
ignored.

## Automatic paste permission

Copying from the history works without special permission. Pasting directly
into another application requires macOS Accessibility permission because the app
posts a synthetic `⌘V` key event.

Choose **Grant Paste Permission…** from the menu-bar menu, then enable Clipboard
Deck under:

```text
System Settings → Privacy & Security → Accessibility
```

Without that permission, Clipboard Deck still copies the selected entry and
shows an explanation with a shortcut to Accessibility settings so you can grant
access or paste manually.

## Build on a Mac

Requirements:

- macOS 13 Ventura or later
- Xcode 15 or later, including Command Line Tools

From Terminal:

```bash
make test
make app
open dist/ClipboardDeck.app
```

Install it for the current machine:

```bash
make install
```

After installing into `/Applications`, open Clipboard Deck's Settings if you
want it to launch automatically at login.

The build script creates an ad-hoc signed local app. Public distribution requires
a paid Apple Developer account, a Developer ID Application signature, hardened
runtime, notarization, and stapling.

You can also open `Package.swift` in Xcode for development.

## Project layout

- `Sources/ClipboardDeck/ClipboardDeckApp.swift`: app lifecycle and menu bar
- `ClipboardMonitor.swift`: pasteboard polling via `changeCount`
- `ClipboardStore.swift`: bounded local history and persistence
- `HotKeyManager.swift`: global `⌘⇧V` registration
- `PopupPanelController.swift`: floating panel and keyboard routing
- `ClipboardPopupView.swift`: Windows-inspired SwiftUI popup
- `PasteController.swift`: copy and Accessibility-assisted paste
- `scripts/build-app.sh`: release build and `.app` assembly

## License

[MIT](LICENSE)
