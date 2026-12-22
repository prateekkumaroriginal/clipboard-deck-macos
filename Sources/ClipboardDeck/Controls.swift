import SwiftUI

/// Pointing-hand cursor and custom tooltip for a hoverable control.
struct DeckHover: ViewModifier {
    let deck: Deck
    let id: String
    var tooltip: (() -> String)?
    var pointer = true
    var onChange: ((Bool) -> Void)?

    @State private var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { frame = geometry.frame(in: .named(DeckRootView.space)) }
                        .onChange(of: geometry.frame(in: .named(DeckRootView.space))) { frame = $0 }
                }
            )
            .onHover { inside in
                if pointer {
                    deck.setPointer(id, inside)
                }
                if let tooltip {
                    if inside {
                        deck.showTooltip(owner: id, text: tooltip(), anchor: frame)
                    } else {
                        deck.hideTooltip(owner: id)
                    }
                }
                onChange?(inside)
            }
            .onDisappear {
                deck.setPointer(id, false)
                deck.hideTooltip(owner: id)
            }
    }
}

extension View {
    func deckHover(
        _ deck: Deck,
        id: String,
        tooltip: (() -> String)? = nil,
        pointer: Bool = true,
        onChange: ((Bool) -> Void)? = nil
    ) -> some View {
        modifier(DeckHover(deck: deck, id: id, tooltip: tooltip, pointer: pointer, onChange: onChange))
    }

    func deckHover(_ deck: Deck, id: String, tooltip: String) -> some View {
        deckHover(deck, id: id, tooltip: { tooltip })
    }
}

/// A 32 × 32 popup header button.
struct HeaderButton: View {
    @ObservedObject var deck: Deck
    let id: String
    let icon: DeckIcon
    let label: String
    var checked = false
    var checkedInk = Palette.headerIcon
    var enabled = true
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            DeckIconView(icon: icon, size: 16)
                .foregroundStyle(checked ? checkedInk : Palette.headerIcon)
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(checked ? Palette.accent : (hovered && enabled ? Palette.raisedHover : Palette.raised))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : Palette.disabledOpacity)
        .accessibilityLabel(label)
        .deckHover(deck, id: id, tooltip: enabled ? { label } : nil, pointer: enabled, onChange: { hovered = $0 })
    }
}

/// An 18 × 18 row action with a centered 14 px icon.
struct ItemActionButton: View {
    enum Tone {
        case tag
        case tagged
        case pin
        case pinned
        case danger
        case restore
    }

    @ObservedObject var deck: Deck
    let id: String
    let icon: DeckIcon
    let tone: Tone
    let label: String
    let tooltip: String
    let action: () -> Void

    @State private var hovered = false

    private var ink: Color {
        switch tone {
        case .danger:
            return hovered ? Palette.dangerInk : Palette.muted
        case .tagged, .pinned:
            return Palette.accent
        case .tag, .pin, .restore:
            return hovered ? Palette.accent : Palette.muted
        }
    }

    private var background: Color {
        guard hovered else { return .clear }
        return tone == .danger ? Palette.dangerHover : Palette.actionHover
    }

    var body: some View {
        Button(action: action) {
            DeckIconView(icon: icon, size: 14)
                .foregroundStyle(ink)
                .frame(width: 18, height: 18)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(background))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .deckHover(deck, id: id, tooltip: { tooltip }, onChange: { hovered = $0 })
    }
}

/// A text button with a hover color.
struct DeckTextButton: View {
    @ObservedObject var deck: Deck
    let id: String
    let title: String
    var label: String?
    var font: Font = .system(size: 13, weight: .semibold)
    var ink: Color = Palette.ink
    var fill: Color
    var hoverFill: Color
    var padding = EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
    var radius: CGFloat = 7
    var minWidth: CGFloat?
    var minHeight: CGFloat?
    var focused = false
    var enabled = true
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(font)
                .foregroundStyle(ink)
                .padding(padding)
                .frame(minWidth: minWidth, minHeight: minHeight)
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill((hovered || focused) && enabled ? hoverFill : fill)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : Palette.disabledOpacity)
        .accessibilityLabel(label ?? title)
        .deckHover(deck, id: id, pointer: enabled, onChange: { hovered = $0 })
    }
}

/// Key caps such as ⌘ ⇧ V.
struct KeyCaps: View {
    let tokens: [String]
    var large = false

    var body: some View {
        if tokens.isEmpty {
            Text("Disabled")
                .font(.system(size: 11).italic())
                .foregroundStyle(Color(hex: 0x9d9fa7))
        } else {
            HStack(spacing: 4) {
                ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                    Text(token)
                        .font(.system(size: large ? 11 : 10, weight: .bold))
                        .foregroundStyle(Color(hex: 0xf4f4f6))
                        .padding(.horizontal, large ? 7 : 5)
                        .padding(.vertical, 1)
                        .frame(minWidth: large ? 30 : 23, minHeight: large ? 22 : 21)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color(hex: 0x222329))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Color(hex: 0x555862), lineWidth: 1)
                        )
                        .shadow(color: .white.opacity(0.07), radius: 0, y: 1)
                }
            }
        }
    }
}

struct TooltipView: View {
    let tooltip: Deck.Tooltip
    let bounds: CGSize

    private static let font = NSFont.systemFont(ofSize: 11, weight: .medium)

    var body: some View {
        let textWidth = (tooltip.text as NSString).size(withAttributes: [.font: Self.font]).width
        let size = CGSize(width: ceil(textWidth) + 20, height: 27)
        let anchor = tooltip.anchor
        let maxX = max(8, bounds.width - size.width - 8)
        let x = min(maxX, max(8, (anchor.midX - size.width / 2).rounded()))
        var y = (anchor.maxY + 8).rounded()
        if y + size.height > bounds.height - 8 {
            y = (anchor.minY - size.height - 8).rounded()
        }

        return Text(tooltip.text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .frame(width: size.width, height: size.height)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x17191f)))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0x454853), lineWidth: 1))
            .shadow(color: .black.opacity(0.42), radius: 7, y: 5)
            .allowsHitTesting(false)
            .place(CGRect(origin: CGPoint(x: x, y: y), size: size))
    }
}
