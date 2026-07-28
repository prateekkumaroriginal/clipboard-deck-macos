# Clipboard Deck for macOS

## Product promise

Clipboard Deck makes recently copied text immediately reusable without forcing
the user to leave the keyboard. `⌘⇧V` opens a compact history popup over the
current workspace, with search, pinning, deletion, and fast paste.

## Initial release

- Native menu-bar utility for macOS 13 and later.
- Text-only clipboard monitoring.
- Maximum 200 entries and 20,000 characters per entry.
- Pinned entries remain at the top but still count toward the total limit.
- Local plaintext persistence with user-only filesystem permissions.
- Automatic paste when Accessibility permission is granted.
- Graceful copy-only behavior when Accessibility permission is absent.
- User-controlled launch-at-login registration through Service Management.

## Non-goals

- Clipboard synchronization or cloud storage.
- Images, files, rich text, or Universal Clipboard management.
- Replacing the normal `⌘V` paste shortcut.
- App Store sandbox distribution in the first release.

## Success criteria

- The popup appears from any normal application using `⌘⇧V`.
- Search accepts text immediately and shows a native blinking caret.
- Keyboard selection and paste complete in under a second.
- Disabling or quitting the app leaves no monitors or hotkeys active.
- Clipboard contents never leave the machine.
