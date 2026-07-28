# Clipboard Deck macOS design

The macOS popup retains the 440 × 580 px dark desktop surface of the GNOME
version while using native type rendering, focus, accessibility, and window
behavior.

## Layout

- Centered on the screen containing the pointer.
- 440 px wide and 580 px tall.
- 14 px outer padding and 14 px corner radius.
- Header, 42 px search field, scrolling history, and keyboard footer.
- History items are at least 64 px tall with a 6 px gap.

## Interaction

- Search receives focus as soon as the popup opens.
- `↑` and `↓` move selection; `Return` pastes; `Escape` closes.
- The pin glyph is 14 px inside an 18 px hit target and rotated 45 degrees.
- Unpinned uses `pin`; pinned uses `pin.fill` in the warm accent.
- Pin background is visible only on hover.
- Clickable controls use the pointing-hand cursor.
- Clicking outside closes the panel.

## Visual system

- Deep neutral background with slightly raised search and item surfaces.
- Warm amber is reserved for focus, selection, and pinned state.
- Selected rows use both a surface change and a 2 px amber outline.
- The interface remains dark to preserve continuity with the original concept.
