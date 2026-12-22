import ClipboardDeckCore
import SwiftUI

/// Preferences shown inside the Deck surface instead of a separate window.
struct SettingsPanel: View {
    @ObservedObject var deck: Deck
    @ObservedObject var shortcuts: ShortcutSettings
    @State private var closeHovered = false

    init(deck: Deck) {
        self.deck = deck
        shortcuts = deck.shortcuts
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    intro
                    sectionLabel("Anywhere")
                    card(ShortcutAction.all.filter(\.isGlobal))
                    note("Shortcuts already used by macOS or another app may not work.")
                    sectionLabel("While Clipboard Deck is open")
                        .padding(.top, 24)
                    card(ShortcutAction.all.filter { !$0.isGlobal })
                    if deck.editShortcutConflict {
                        note("F2 edits text entries. Reassign any other shortcut that uses F2.")
                    }
                    sectionLabel("This Mac")
                        .padding(.top, 24)
                    systemCard
                    if let error = deck.loginItemError {
                        note(error)
                    }
                }
                .frame(width: min(572, deck.layout.settings.width - 108))
                .frame(maxWidth: .infinity)
                .padding(.bottom, 34)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(hex: 0x202126))
                .shadow(color: .black.opacity(0.55), radius: 35, y: 24)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private var header: some View {
        HStack {
            DeckTextButton(
                deck: deck, id: "settings-back", title: "Back",
                label: "Back to clipboard history",
                font: .system(size: 11, weight: .semibold),
                ink: Color(hex: 0xededf0),
                fill: Color(hex: 0x37383f), hoverFill: Color(hex: 0x45464e),
                padding: EdgeInsets(top: 0, leading: 11, bottom: 0, trailing: 11),
                radius: 8, minWidth: 50, minHeight: 31
            ) {
                deck.setSettingsVisible(false)
            }
            .frame(width: 70, alignment: .leading)
            Spacer()
            VStack(spacing: 2) {
                Text("Clipboard Deck")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: 0xf3f3f5))
                Text("Preferences")
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: 0xa9aab0))
            }
            Spacer()
            Button {
                deck.close()
            } label: {
                DeckIconView(icon: .close, size: 14)
                    .foregroundStyle(Color(hex: 0xe4e4e7))
                    .frame(width: 30, height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(closeHovered ? Color(hex: 0x45464e) : Color(hex: 0x37383f))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close settings")
            .deckHover(deck, id: "settings-close", onChange: { closeHovered = $0 })
            .frame(width: 70, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(height: 50)
        .background(Color(hex: 0x292a30))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(hex: 0x15161a)).frame(height: 1)
        }
    }

    private var intro: some View {
        HStack(spacing: 13) {
            DeckIconView(icon: .keyboard, size: 24)
                .foregroundStyle(Color(hex: 0xa9abb2))
                .frame(width: 52, height: 52)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x2c2d33)))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(hex: 0x3b3d44), lineWidth: 1)
                )
            Text("Keyboard shortcuts")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Color(hex: 0xfafafa))
            Spacer()
            DeckTextButton(
                deck: deck, id: "reset-all", title: "Reset all",
                label: "Reset all keyboard shortcuts",
                font: .system(size: 12, weight: .semibold),
                ink: Color(hex: 0xededf0),
                fill: Color(hex: 0x393a42), hoverFill: Color(hex: 0x484a53),
                padding: EdgeInsets(top: 3, leading: 13, bottom: 3, trailing: 13),
                radius: 8, minHeight: 32,
                enabled: shortcuts.hasChanges
            ) {
                shortcuts.resetAll()
            }
        }
        .frame(minHeight: 84)
        .padding(.top, 8)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .heavy))
            .foregroundStyle(Color(hex: 0xc7c8ce))
            .padding(.leading, 10)
            .padding(.bottom, 9)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(Color(hex: 0x90929a))
            .padding(.top, 8)
            .padding(.leading, 10)
    }

    private func cardBackground<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x2c2d33)))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color(hex: 0x3b3d44), lineWidth: 1)
            )
    }

    private var separator: some View {
        Rectangle().fill(Color(hex: 0x404149)).frame(height: 1)
    }

    private func card(_ actions: [ShortcutAction]) -> some View {
        cardBackground {
            ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                if index > 0 {
                    separator
                }
                ShortcutRow(deck: deck, shortcuts: shortcuts, action: action)
            }
        }
    }

    private var systemCard: some View {
        cardBackground {
            SettingsRow(title: "Open at login", subtitle: "Starts Clipboard Deck when you log in") {
                Toggle("", isOn: Binding(
                    get: { deck.launchAtLogin },
                    set: { deck.setLaunchAtLogin($0) }
                ))
                .toggleStyle(.switch)
                .tint(Palette.accent)
                .labelsHidden()
                .accessibilityLabel("Open at login")
            }
            separator
            SettingsRow(
                title: "Paste directly",
                subtitle: deck.accessibilityTrusted
                    ? "Enabled. Entries paste into the previous app."
                    : "Needs Accessibility access. Entries are copied until it is granted."
            ) {
                if deck.accessibilityTrusted {
                    Text("Enabled")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                } else {
                    DeckTextButton(
                        deck: deck, id: "grant-access", title: "Grant Access",
                        label: "Open Accessibility settings",
                        font: .system(size: 12, weight: .semibold),
                        ink: Color(hex: 0xeeeeef),
                        fill: Color(hex: 0x383a42), hoverFill: Color(hex: 0x444650),
                        padding: EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10),
                        radius: 8, minHeight: 32
                    ) {
                        deck.grantAccessibility()
                    }
                }
            }
        }
    }
}

private struct SettingsRow<Accessory: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: 0xf0f0f2))
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: 0xa9abb2))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            accessory()
        }
        .padding(EdgeInsets(top: 7, leading: 15, bottom: 7, trailing: 11))
        .frame(minHeight: 66)
    }
}

private struct ShortcutRow: View {
    @ObservedObject var deck: Deck
    @ObservedObject var shortcuts: ShortcutSettings
    let action: ShortcutAction

    @State private var resetHovered = false
    @State private var editHovered = false

    var body: some View {
        SettingsRow(title: action.title, subtitle: action.subtitle) {
            HStack(spacing: 8) {
                if !shortcuts.isDefault(action.id) {
                    Button {
                        shortcuts.reset(action.id)
                    } label: {
                        DeckIconView(icon: .reset, size: 14)
                            .foregroundStyle(resetHovered ? .white : Color(hex: 0xbfc0c7))
                            .frame(width: 28, height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(resetHovered ? Color(hex: 0x42444c) : .clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Reset \(action.title)")
                    .deckHover(deck, id: "reset-\(action.id.rawValue)", onChange: { resetHovered = $0 })
                }
                Button {
                    deck.openRecorder(action)
                } label: {
                    KeyCaps(tokens: shortcuts.shortcut(action.id)?.tokens ?? [])
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .frame(minWidth: 88, minHeight: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(editHovered ? Color(hex: 0x444650) : Color(hex: 0x383a42))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(editHovered ? Color(hex: 0x656873) : Color(hex: 0x4b4d56), lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Change \(action.title)")
                .deckHover(deck, id: "edit-\(action.id.rawValue)", onChange: { editHovered = $0 })
            }
        }
    }
}
