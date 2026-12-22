import ClipboardDeckCore
import SwiftUI

/// Full-screen scrim that blocks clicks to the layers beneath.
private struct Scrim<Content: View>: View {
    let color: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            color
                .contentShape(Rectangle())
                .onTapGesture {}
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct DialogCard: ViewModifier {
    let width: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(width: width)
            .foregroundStyle(Palette.ink)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Palette.dialog)
                    .shadow(color: .black.opacity(0.5), radius: 15, y: 12)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Palette.dialogBorder, lineWidth: 1)
            )
    }
}

struct ClearConfirmDialog: View {
    @ObservedObject var deck: Deck

    var body: some View {
        Scrim(color: Palette.dialogScrim) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Clear clipboard history?")
                    .font(.system(size: 16, weight: .bold))
                Text("All items will move to Recycle Bin and remain restorable for seven days.")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(hex: 0xc5c6ce))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Spacer()
                    DeckTextButton(
                        deck: deck, id: "clear-cancel", title: "Cancel",
                        label: "Cancel clearing clipboard history",
                        fill: Color(hex: 0x343741), hoverFill: Color(hex: 0x414550),
                        focused: deck.confirmFocus == .cancel
                    ) {
                        deck.hideClearConfirmation()
                    }
                    DeckTextButton(
                        deck: deck, id: "clear-delete", title: "Delete",
                        label: "Delete clipboard history to Recycle Bin",
                        ink: Color(hex: 0x2b1111),
                        fill: Palette.errorInk, hoverFill: Color(hex: 0xffc6c1),
                        focused: deck.confirmFocus == .delete
                    ) {
                        deck.confirmClearHistory()
                    }
                }
            }
            .modifier(DialogCard(width: 320))
        }
    }
}

struct TextEditDialog: View {
    @ObservedObject var deck: Deck

    var body: some View {
        Scrim(color: Palette.dialogScrim) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Edit clipboard text")
                    .font(.system(size: 16, weight: .bold))
                DeckTextView(deck: deck)
                    .frame(height: 184)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.popup))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color(hex: 0x555966), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                if let error = deck.textEdit?.error {
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.errorInk)
                }
                HStack(spacing: 8) {
                    Text("⌘Return to save")
                        .font(.system(size: 13))
                        .foregroundStyle(Color(hex: 0xc5c6ce))
                    Spacer()
                    DeckTextButton(
                        deck: deck, id: "edit-cancel", title: "Cancel",
                        fill: Color(hex: 0x343741), hoverFill: Color(hex: 0x414550)
                    ) {
                        deck.finishTextEdit(save: false)
                    }
                    DeckTextButton(
                        deck: deck, id: "edit-save", title: "Save",
                        ink: Palette.onAccent,
                        fill: Palette.accent, hoverFill: Palette.accentHover
                    ) {
                        deck.finishTextEdit(save: true)
                    }
                }
            }
            .modifier(DialogCard(width: 396))
        }
    }
}

struct ShortcutRecorderDialog: View {
    @ObservedObject var deck: Deck

    var body: some View {
        let state = deck.recorder
        let hasError = state?.error != nil
        let canSet = state?.candidate != nil && !hasError

        Scrim(color: Palette.recorderScrim) {
            VStack(spacing: 8) {
                Text(state?.action.title ?? "Set shortcut")
                    .font(.system(size: 19, weight: .heavy))
                    .foregroundStyle(Color(hex: 0xf3f3f5))
                    .multilineTextAlignment(.center)
                KeyCaps(tokens: state?.shown?.tokens ?? [], large: true)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0x202126)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(hasError ? Color(hex: 0xd15d61) : Color(hex: 0x464851), lineWidth: 1)
                    )
                    .padding(.top, 7)
                Text(state?.error ?? ShortcutRules.prompt)
                    .font(.system(size: 11))
                    .foregroundStyle(hasError ? Palette.errorInk : Color(hex: 0xc5c6cc))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 17)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Spacer()
                    DeckTextButton(
                        deck: deck, id: "recorder-cancel", title: "Cancel",
                        font: .system(size: 12, weight: .bold),
                        ink: Color(hex: 0xededf0),
                        fill: Color(hex: 0x393a42), hoverFill: Color(hex: 0x484a53),
                        padding: EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10),
                        radius: 8, minHeight: 28
                    ) {
                        deck.closeRecorder()
                    }
                    DeckTextButton(
                        deck: deck, id: "recorder-set", title: "Set",
                        font: .system(size: 12, weight: .bold),
                        ink: Color(hex: 0x251c0d),
                        fill: Palette.accent, hoverFill: Color(hex: 0xf1b84f),
                        padding: EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10),
                        radius: 8, minHeight: 28,
                        enabled: canSet
                    ) {
                        deck.commitRecorder()
                    }
                }
                .padding(.top, 10)
            }
            .padding(EdgeInsets(top: 24, leading: 25, bottom: 20, trailing: 25))
            .frame(width: 390, height: 250)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(hex: 0x2a2b31))
                    .shadow(color: .black.opacity(0.48), radius: 24, y: 18)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(hex: 0x4c4e57), lineWidth: 1)
            )
        }
    }
}
