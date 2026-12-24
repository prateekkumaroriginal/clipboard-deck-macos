import ClipboardDeckCore
import SwiftUI

struct DeckRootView: View {
    static let space = "deck"
    @ObservedObject var deck: Deck

    var body: some View {
        let layout = deck.layout
        ZStack(alignment: .topLeading) {
            Palette.backdrop
                .contentShape(Rectangle())
                .onTapGesture { deck.close() }
                .accessibilityLabel("Close Clipboard Deck")

            if deck.showSettings {
                SettingsPanel(deck: deck)
                    .place(layout.settings)
            } else {
                PopupView(deck: deck)
                    .place(layout.popup)
            }

            if deck.showHelp {
                HelpPanel(deck: deck)
                    .place(layout.help)
            }

            if deck.clearConfirmVisible {
                ClearConfirmDialog(deck: deck)
            }
            if deck.recorder != nil {
                ShortcutRecorderDialog(deck: deck)
            }
            if deck.textEdit != nil {
                TextEditDialog(deck: deck)
            }

            if let tooltip = deck.tooltip {
                TooltipView(tooltip: tooltip, bounds: deck.screenSize)
            }
        }
        .frame(width: deck.screenSize.width, height: deck.screenSize.height, alignment: .topLeading)
        .coordinateSpace(name: Self.space)
        .opacity(deck.overlayOpacity)
        .environment(\.colorScheme, .dark)
    }
}

struct PopupView: View {
    @ObservedObject var deck: Deck
    @ObservedObject var library: ClipboardLibrary

    init(deck: Deck) {
        self.deck = deck
        library = deck.library
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            searchField
            if deck.editingNicknameID != nil {
                NicknameEditor(deck: deck)
            }
            HistoryList(deck: deck)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Palette.popup)
                .shadow(color: .black.opacity(0.48), radius: 15, y: 12)
                // Scale only the card: scaling the list shifts its scroll offset.
                .scaleEffect(deck.popupScale)
        )
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(deck.title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
            Spacer(minLength: 0)

            HeaderButton(
                deck: deck, id: "help", icon: .help,
                label: deck.showHelp ? "Hide help" : "Show help",
                checked: deck.showHelp
            ) {
                deck.setHelpVisible(!deck.showHelp)
            }
            HeaderButton(
                deck: deck, id: "pause", icon: .pause,
                label: library.isPaused ? "Resume clipboard capture" : "Pause clipboard capture",
                checked: library.isPaused,
                checkedInk: Palette.onAccent
            ) {
                deck.togglePause()
            }
            if deck.showTrash {
                HeaderButton(
                    deck: deck, id: "restore-all", icon: .restoreAll,
                    label: "Restore all archived items",
                    enabled: deck.canRestoreAll
                ) {
                    deck.restoreAll()
                }
            } else {
                HeaderButton(
                    deck: deck, id: "clear", icon: .clear,
                    label: "Clear clipboard history",
                    enabled: deck.canClear
                ) {
                    deck.showClearConfirmation()
                }
            }
            HeaderButton(
                deck: deck, id: "trash", icon: .recycleBin,
                label: deck.showTrash ? "Show clipboard history" : "Show Recycle Bin",
                checked: deck.showTrash
            ) {
                deck.toggleTrash()
            }
            HeaderButton(deck: deck, id: "settings", icon: .settings, label: "Open settings") {
                deck.setSettingsVisible(true)
            }
        }
        .frame(height: 34)
    }

    private var searchField: some View {
        let focused = deck.focus == .search
        return DeckTextField(
            deck: deck,
            role: .search,
            text: $deck.query,
            placeholder: "Search copied items or nicknames"
        )
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.raised))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(focused ? Palette.accent : Palette.searchBorder, lineWidth: focused ? 2 : 1)
        )
    }
}

struct NicknameEditor: View {
    @ObservedObject var deck: Deck

    var body: some View {
        let focused = deck.focus == .nickname
        HStack(spacing: 8) {
            Text("Nickname")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
            DeckTextField(
                deck: deck,
                role: .nickname,
                text: $deck.nicknameDraft,
                placeholder: "e.g. greeting",
                fontSize: 13,
                maxLength: HistoryLimits.maxNicknameCharacters
            )
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.popup))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(focused ? Palette.accent : Color(hex: 0x555966), lineWidth: 1)
            )
            DeckTextButton(
                deck: deck,
                id: "nickname-save",
                title: "Save",
                label: "Save nickname",
                font: .system(size: 12, weight: .semibold),
                ink: Palette.onAccent,
                fill: Palette.accent,
                hoverFill: Palette.accentHover,
                padding: EdgeInsets(top: 4, leading: 9, bottom: 4, trailing: 9),
                radius: 6
            ) {
                deck.finishNicknameEdit(save: true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(minHeight: 38)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0x24262e)))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color(hex: 0x4b4435), lineWidth: 1)
        )
    }
}

struct HistoryList: View {
    @ObservedObject var deck: Deck

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                if deck.visibleItems.isEmpty {
                    Text(deck.emptyText)
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 70)
                        .frame(maxWidth: .infinity)
                } else {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(deck.visibleItems.enumerated()), id: \.element.id) { index, item in
                            HistoryRow(deck: deck, item: item, index: index)
                                .id(item.id)
                        }
                    }
                }
            }
            .scrollIndicators(.automatic)
            .onChange(of: deck.scrollTarget) { target in
                guard let target else { return }
                proxy.scrollTo(target)
            }
        }
        // The panel is reused, so a new identity discards the old scroll offset.
        .id(deck.openCount)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct HistoryRow: View {
    @ObservedObject var deck: Deck
    let item: HistoryItem
    let index: Int

    private var selected: Bool { index == deck.selectedIndex }
    private var hovered: Bool { deck.hoveredRowID == item.id }
    private var archived: Bool { deck.showTrash }
    private var showActions: Bool { selected || hovered }

    private var background: Color {
        if archived && hovered { return Palette.itemArchivedHover }
        if selected { return Palette.itemSelected }
        if archived { return Palette.itemArchived }
        return hovered ? Palette.itemHover : Palette.item
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
            if archived {
                trashActions
            } else {
                historyActions
            }
        }
        .padding(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 10))
        .frame(minHeight: 64, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(background))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(selected ? Palette.accent : .clear, lineWidth: 2)
        )
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onTapGesture {
            if !archived {
                deck.activate(item, paste: true)
            }
        }
        .deckHover(deck, id: "row-\(item.id)", pointer: !archived, onChange: { deck.setRowHover(item.id, $0) })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityName)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var accessibilityName: String {
        let nickname = item.nickname.map { ", nickname \($0)" } ?? ""
        return item.kind == .image
            ? "Paste screenshot\(nickname)"
            : "Paste \(compactPreview(item.text))\(nickname)"
    }

    @ViewBuilder
    private var labels: some View {
        if let nickname = item.nickname {
            Text(nickname)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.accent)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        if archived, let deletedAt = item.deletedAt {
            Text(archiveExpiryLabel(deletedAt: deletedAt, now: Date().timeIntervalSince1970 * 1000))
                .font(.system(size: 11))
                .foregroundStyle(Palette.muted)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var content: some View {
        if item.kind == .image {
            HStack(spacing: 12) {
                Thumbnail(url: deck.imageURL(for: item))
                VStack(alignment: .leading, spacing: 3) {
                    labels
                    preview("Screenshot")
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                labels
                preview(compactPreview(item.text))
            }
        }
    }

    private func preview(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    @ViewBuilder
    private var historyActions: some View {
        if showActions && item.kind == .text {
            ItemActionButton(
                deck: deck, id: "edit-\(item.id)", icon: .edit, tone: .tag,
                label: "Edit clipboard text", tooltip: "Edit clipboard text"
            ) {
                deck.startTextEdit(item)
            }
        }
        if showActions {
            ItemActionButton(
                deck: deck, id: "nickname-\(item.id)", icon: .hash,
                tone: item.nickname == nil ? .tag : .tagged,
                label: item.nickname.map { "Edit nickname \($0)" } ?? "Add nickname",
                tooltip: item.nickname == nil ? "Add nickname" : "Edit nickname"
            ) {
                deck.startNicknameEdit(item)
            }
            ItemActionButton(
                deck: deck, id: "archive-\(item.id)", icon: .archive, tone: .danger,
                label: "Archive item to Recycle Bin", tooltip: "Archive to Recycle Bin"
            ) {
                deck.archive(item)
            }
        }
        if showActions || item.pinned {
            ItemActionButton(
                deck: deck, id: "pin-\(item.id)", icon: .pin(filled: item.pinned),
                tone: item.pinned ? .pinned : .pin,
                label: item.pinned ? "Unpin item" : "Pin item",
                tooltip: item.pinned ? "Unpin item" : "Pin item"
            ) {
                deck.togglePin(item)
            }
        }
    }

    @ViewBuilder
    private var trashActions: some View {
        if showActions {
            ItemActionButton(
                deck: deck, id: "restore-\(item.id)", icon: .restore, tone: .restore,
                label: "Restore archived item", tooltip: "Restore item"
            ) {
                deck.restore(item)
            }
            ItemActionButton(
                deck: deck, id: "delete-\(item.id)", icon: .delete, tone: .danger,
                label: "Delete archived item permanently", tooltip: "Delete permanently"
            ) {
                deck.deletePermanently(item)
            }
        }
    }
}

struct Thumbnail: View {
    let url: URL?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Palette.thumbnail)
            if let url, let image = ThumbnailCache.shared.image(for: url) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 56, maxHeight: 56)
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(Palette.muted)
            }
        }
        .frame(width: 76, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
