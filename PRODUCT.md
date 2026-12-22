# Clipboard Deck

## Register

product

## Users

The primary user works on a Mac across code editors, browsers, terminals, and native applications and wants to reuse recently copied content without leaving the keyboard.

## Product Purpose

Clipboard Deck provides a Windows-style clipboard history on macOS, ported from Clipboard Deck for GNOME Shell. A global shortcut opens a focused flyout over the current application. The user can customize its action shortcuts, search or navigate recent content, paste it into the previous application, pin and nickname useful entries, and manage local history through a seven-day Recycle Bin. Success means the third-most-recent item can be found and reused in a few seconds without touching the pointer.

## Brand Personality

Quiet, capable, trustworthy.

## Anti-references

- A menu-bar dropdown that feels detached from the active task.
- A large dashboard or separate application window.
- Decorative glass effects, neon accents, or heavy animation.
- An interface that hides privacy state or stores unbounded history.
- A pixel-for-pixel copy of Microsoft visual assets.

## Design Principles

1. Keep the current task in place. The popup overlays the active application without activating Clipboard Deck, so focus returns predictably.
2. Make the keyboard path complete. Every primary action must work without a pointer.
3. Prefer honest behavior over fragile magic. Direct paste falls back to copy-only when focus safety or permission is uncertain.
4. Make privacy state obvious. Pause, exclusions, retention, and clearing must be easy to understand.
5. Stay light. Clipboard capture and persistence must stay bounded and off the main thread where it matters.

## Accessibility & Inclusion

Target WCAG 2.2 AA contrast. Selection must not depend on color or hover alone. Support keyboard-only use, VoiceOver labels, and reduced-motion preferences. Popup placement and focus behavior must remain predictable across multiple displays.

## Platform differences from GNOME

- Default shortcuts use `⌘` where GNOME uses `Ctrl`: `⌘⇧V` opens, `⌘P` pins, `⌘N` names, and `⌘Return` saves an edit.
- Archiving uses forward Delete (`⌦`), because the Mac Delete key is Backspace.
- Pasting sends `⌘V` and requires Accessibility permission.
- Terminals receive a saved screenshot's file path instead of image data.
- A menu-bar icon offers Open, Pause, Settings, and Quit, since a Mac background app has no other way to quit.
- Settings adds **Open at login** and **Paste directly** permission status.
