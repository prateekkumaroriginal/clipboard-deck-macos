# Design System

The macOS app reproduces the GNOME extension's design. Values below match its
stylesheet and are implemented in `Sources/ClipboardDeck/Theme.swift`.

## Theme

A compact desktop command surface that appears during focused work in mixed ambient light. The interface is dark. Visual density is deliberate and practical.

## Color

The strategy is restrained: neutral surfaces with one warm selection accent and a deep aubergine text-selection accent.

```css
:root {
  --color-bg: oklch(0.16 0.008 285);
  --color-surface: oklch(0.22 0.010 285);
  --color-surface-raised: oklch(0.27 0.012 285);
  --color-ink: oklch(0.96 0.004 285);
  --color-muted: oklch(0.75 0.010 285);
  --color-primary: oklch(0.78 0.16 91);
  --color-accent: oklch(0.48 0.14 315);
  --color-danger: oklch(0.64 0.20 28);
}
```

Implementation uses the GNOME stylesheet's fixed sRGB equivalents (popup `#1c1e25`, raised `#2b2e37`, accent `#e7aa3d`, selection `#7c3d81`).

## Typography

Use the system font. The popup title is 18 pt bold, item text is 14 pt semibold, nicknames are 12 pt medium, and metadata is 11–12 pt regular. Text previews use one line with a trailing ellipsis.

## Layout

- Full-screen backdrop on the display containing the pointer, `rgba(7, 7, 10, 0.64)`; clicking it closes the popup.
- Popup width: 440 pt.
- Popup height: 580 pt, or the display height minus 96 pt, whichever is smaller (minimum 420 pt).
- Placement: horizontally centered, 42% down from the top.
- Outer padding: 14 pt. Search-to-list gap: 12 pt. List item gap: 6 pt.
- Item padding: 10 pt (12 pt leading); minimum item height 64 pt.

## Shape and Depth

- Popup radius: 14 pt with a strong shadow and no decorative border.
- Search and item radius: 9 pt.
- Selected items use a 2 pt warm outline plus a surface change.

## Components

### Clipboard Deck Popup

One overlay window containing header, search, history list, and empty state. It closes on `Escape`, outside click, shortcut toggle, Space change, focus moving to another app, or screen lock. The window never activates Clipboard Deck, so the previous app stays frontmost.

### Search

Always visible. Placeholder: “Search copied items or nicknames”. A query that starts with `#` searches without the marker and puts matching nicknames before matching clipboard content. Existing pin and recency order remains intact within each group. There is no leading search icon. Focus is available immediately with a native blinking caret, and arrow navigation works without pointer focus.

### History Item

Shows a text preview or image thumbnail, optional searchable nickname, and pin state. Time metadata is omitted for active items. The nickname appears in warm accent text at the item’s top-left. A selected or hovered item shows edit (text only), hash, archive, and pin actions; an inactive pinned item shows only its pin; an inactive unpinned item shows no actions. Every item action uses the same 18 pt hit target and centered 14 pt symbolic icon. The rightmost pin uses one geometry, rotated 45°, stroked when unpinned and solid-filled when pinned. The archive-box icon moves an item to the Recycle Bin. Permanent deletion uses the trash-can icon so the two actions remain visually distinct. The subtle background appears only while a control is hovered. Destructive hover states use a clear crimson treatment. All clickable controls use the pointing-hand cursor.

### Privacy Control

Header icons open the Help guide, toggle capture pause, open a ban-circle clear-history confirmation, restore all archived items, open the Recycle Bin, and open Settings inline. The Recycle Bin uses a bin-with-recycling-arrows icon rather than the permanent-delete trash can. Confirming clear archives all active history. Archiving does not change the system clipboard. Recycle Bin entries remain recoverable for seven days; they display their expiry and offer Restore or permanent Delete, after which their unreferenced saved image files are removed. Paused state changes the button state, label, and empty-state copy so it is not communicated by color alone.

### Settings

The gear hides the compact history popup and shows the full-size Preferences design inside the same overlay. A back button and `Escape` return to history. Shortcut recording uses a key-cap dialog as a modal layer within the same surface; it rejects duplicate shortcuts, reserved navigation keys, and unmodified typing keys. A “This Mac” section shows Open at login and paste permission.

### Help Guide

The question-mark header control opens a compact attached panel. Its accent-yellow “Guide” title is followed by the currently configured keyboard shortcuts, a legend explaining every toolbar and item-action icon, and a local-storage privacy note. The panel appears beside the popup when space permits and overlays it on narrow displays. `Escape` closes Help before it closes Clipboard Deck.

## Motion

Open uses a 160 ms opacity plus small scale transition with an ease-out curve; close fades over 110 ms. Reduce Motion uses opacity only. Selection movement has no animation.
