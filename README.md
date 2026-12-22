# Clipboard Deck for macOS

Clipboard Deck is a keyboard-first clipboard history popup for macOS 13 and
later. It keeps a bounded, searchable history of copied text and screenshots and
presents it in a compact Windows-inspired interface.

It is a native macOS port of
[Clipboard Deck for GNOME Shell](https://github.com/prateekkumaroriginal/gnome-shell-clipboard-deck),
with the same features, keyboard model, history format, and visual design.

## Features

- Search up to 200 recent text and image entries, plus entries with `#` nicknames that do not count toward that limit.
- Give any entry a searchable nickname with `⌘N` or its `#` button.
- Start a search with `#` to put matching nicknames before content matches.
- Put new screenshots on the clipboard as soon as macOS saves them, ready for `⌘V`.
- See screenshot thumbnails and put a saved screenshot back on the clipboard.
- Navigate with `↑` and `↓`.
- Press `Return` to copy and paste the selected entry into the app you were using.
- Press `⇧Return` to copy without pasting.
- Press `⌘P` to pin or unpin an entry.
- Press `⌘N` to add, edit, or clear the selected entry's nickname.
- Press `F2` or click the pencil to edit a text entry. Press `⌘Return` to save or `Escape` to cancel. Use the usual copy or paste action to put the saved text on the clipboard.
- Archive an entry with its archive-box icon or forward Delete (`⌦`, or `Fn+Delete` on compact keyboards); archived entries can be restored individually or all at once from the Recycle Bin for seven days. The normal Delete key keeps editing the search field.
- Press `Escape` to close the popup, or click outside it.
- Customize the global shortcut plus copy-only, pin, and nickname shortcuts in the in-panel Settings view. `Return` for paste and `⌦` for archiving remain fixed.
- Open the keyboard-and-icon guide, pause capture, clear history after confirmation, restore all archived entries, open the Recycle Bin, or open Settings from the popup header. Clearing moves entries to the Recycle Bin, and none of these controls clear the system clipboard.

## Shortcut

`⌘⇧V` opens Clipboard Deck from any app. To change it, open the gear in the
popup header (or **Settings…** from the menu-bar icon), select **Open Clipboard
Deck**, and press a new key combination. Duplicate shortcuts, arrow keys, and
unmodified typing keys are rejected.

## Automatic paste permission

Copying from the history works without special permission. Pasting directly
into another app requires Accessibility permission because Clipboard Deck sends
a `⌘V` key press after the popup closes.

Open Settings, then choose **Grant Access** next to **Paste directly**, and
enable Clipboard Deck under:

```text
System Settings → Privacy & Security → Accessibility
```

Without that permission, Clipboard Deck still copies the selected entry and
explains how to grant access, so you can paste manually.

## Instant screenshots

macOS does not save a screenshot until its floating thumbnail disappears, about
five seconds after the capture. To make screenshots available right away, turn
off **Show Floating Thumbnail** under Options in the Screenshot app (`⌘⇧5`), or run:

```sh
defaults write com.apple.screencapture show-thumbnail -bool false
```

## Privacy

Clipboard Deck reads text and images from the macOS pasteboard so it can maintain
its history. It never transmits clipboard contents or makes network requests.
Content that password managers mark as concealed or transient
([nspasteboard.org](http://nspasteboard.org)) is never captured, and capture
stops while the screen is locked.

History is stored locally as plaintext at:

```text
~/Library/Application Support/Clipboard Deck/history.json
```

Screenshot files are stored alongside it in the private `images/` directory.
The directory is accessible only to the current user, and the history and image
files are written with mode `0600`. Clipboard histories can contain passwords,
tokens, and other sensitive content; pause capture when handling sensitive data.
Entries longer than 20,000 characters are ignored. Individual images larger than
25 MiB are ignored, and saved images are capped at 250 MiB total, including
images with nicknames. Clearing an entry's nickname returns it to the 200-entry
limit. Pinning alone does not exempt an entry from that limit.

History saved by earlier versions of the macOS app is read and upgraded
automatically.

## Build and test

Requirements:

- macOS 13 Ventura or later
- Xcode 15 or later, or the Command Line Tools with Swift 5.9 or later

```bash
make test      # history, search, and shortcut checks
make app       # builds dist/ClipboardDeck.app
make install   # copies it to /Applications and opens it
```

`make run` opens the popup with a throwaway history in `.build/dev-data`, so
development never touches your real history. The same is available directly:

```bash
CLIPBOARD_DECK_DATA_DIR=/tmp/deck dist/ClipboardDeck.app/Contents/MacOS/ClipboardDeck --open
```

Other development flags: `--settings`, `--help-guide`, `--recycle-bin`, and
`--recorder`.

The build script creates an ad-hoc signed app for local use. Public distribution
requires a Developer ID signature, hardened runtime, notarization, and stapling.

After installing into `/Applications`, turn on **Open at login** in Settings if
you want Clipboard Deck to start automatically.

## Source layout

- `Sources/ClipboardDeckCore/`: history store, search, and shortcut rules (no AppKit)
- `Sources/ClipboardDeck/Deck.swift`: popup state, keyboard routing, and the overlay window
- `Sources/ClipboardDeck/PopupView.swift`, `HelpPanel.swift`, `SettingsPanel.swift`, `Dialogs.swift`: SwiftUI presentation
- `Sources/ClipboardDeck/ClipboardLibrary.swift`: persistence, saved images, and Recycle Bin expiry
- `Sources/ClipboardDeck/ClipboardMonitor.swift`: pasteboard capture
- `Sources/ClipboardDeck/PasteController.swift`: focus return and `⌘V`
- `Sources/ClipboardDeck/HotKeyManager.swift`: global shortcut
- `Sources/ClipboardDeck/Icons.swift`: the GNOME extension's symbolic icons, drawn from their SVG paths
- `Sources/ClipboardDeckChecks/`: checks run by `make test`
- `PRODUCT.md` and `DESIGN.md`: product and visual contracts

## License

[MIT](LICENSE)
