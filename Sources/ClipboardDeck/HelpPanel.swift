import SwiftUI

struct HelpPanel: View {
    @ObservedObject var deck: Deck
    @State private var closeHovered = false

    private let icons: [(DeckIcon, String, String)] = [
        (.help, "Help", "Open this guide"),
        (.pause, "Pause", "Pause or resume capture"),
        (.clear, "Clear", "Move all history to Recycle Bin"),
        (.recycleBin, "Recycle Bin", "Open archived items"),
        (.settings, "Settings", "Customize keyboard shortcuts"),
        (.archive, "Archive", "Move an item to Recycle Bin"),
        (.restoreAll, "Restore", "Restore archived items"),
        (.hash, "Nickname", "Add or edit a nickname"),
        (.edit, "Edit", "Change the text of an item"),
        (.pin(filled: true), "Pin", "Keep an item in history"),
        (.delete, "Delete", "Delete an item permanently"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Guide")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Palette.accent)
                Spacer()
                Button {
                    deck.setHelpVisible(false)
                } label: {
                    DeckIconView(icon: .close, size: 16)
                        .foregroundStyle(.white)
                        .padding(4)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(closeHovered ? Color(hex: 0x3f424c) : .clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close help")
                .deckHover(deck, id: "help-close", onChange: { closeHovered = $0 })
            }
            .frame(height: 30)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Rectangle()
                .fill(Color(hex: 0x454853))
                .frame(height: 1)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    sectionTitle("Keyboard shortcuts")
                    ForEach(Array(deck.shortcutDefinitions.enumerated()), id: \.offset) { _, row in
                        shortcutRow(keys: row.0, description: row.1)
                    }

                    sectionTitle("Icon meanings")
                        .padding(.top, 18)
                    VStack(spacing: 7) {
                        ForEach(Array(icons.enumerated()), id: \.offset) { _, entry in
                            iconCard(entry.0, title: entry.1, description: entry.2)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Private by design")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(hex: 0xe2e3e8))
                        Text("Your history stays on this Mac. Recycle Bin items are cleared after seven days.")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(hex: 0xbbbcc4))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x24262e)))
                    .padding(.top, 11)
                }
                .padding(EdgeInsets(top: 14, leading: 16, bottom: 18, trailing: 16))
            }
        }
        .foregroundStyle(Palette.ink)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Palette.popup)
                .shadow(color: .black.opacity(0.48), radius: 15, y: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color(hex: 0x343741), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color(hex: 0xd8d9df))
            .padding(.bottom, 9)
    }

    private func shortcutRow(keys: [String], description: String) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 3) {
                ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                    Text(key)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xe6e7ec))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .frame(minWidth: 19)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x30333c)))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(hex: 0x494d59), lineWidth: 1))
                }
            }
            .frame(width: 90, alignment: .leading)
            Text(description)
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 34)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(hex: 0x343741)).frame(height: 1)
        }
    }

    private func iconCard(_ icon: DeckIcon, title: String, description: String) -> some View {
        HStack(spacing: 7) {
            DeckIconView(icon: icon, size: 14)
                .foregroundStyle(Palette.accent)
                .frame(width: 27, height: 27)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.itemSelected))
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(hex: 0xe2e3e8))
                Text(description)
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.muted)
                    .padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(8)
        .frame(minHeight: 40)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x292c34)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(hex: 0x383b45), lineWidth: 1)
        )
    }
}
