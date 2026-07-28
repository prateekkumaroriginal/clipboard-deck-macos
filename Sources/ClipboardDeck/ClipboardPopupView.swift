import AppKit
import SwiftUI

struct ClipboardPopupView: View {
    @ObservedObject var store: ClipboardStore
    @ObservedObject var state: PopupState
    let onActivate: (HistoryItem, Bool) -> Void

    @FocusState private var searchFocused: Bool

    private let accent = Color(red: 0.91, green: 0.67, blue: 0.24)
    private let surface = Color(red: 0.11, green: 0.12, blue: 0.15)
    private let raised = Color(red: 0.17, green: 0.18, blue: 0.22)

    var body: some View {
        VStack(spacing: 12) {
            header
            searchField
            history
            footer
        }
        .padding(14)
        .frame(width: 440, height: 580)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        }
        .onAppear {
            state.synchronize(with: store.visibleItems)
            DispatchQueue.main.async {
                searchFocused = true
            }
        }
        .onChange(of: store.query) { _ in
            state.synchronize(with: store.visibleItems)
        }
        .onChange(of: store.items) { _ in
            state.synchronize(with: store.visibleItems)
        }
    }

    private var header: some View {
        HStack {
            Text("Clipboard Deck")
                .font(.system(size: 18, weight: .bold))

            Spacer()

            Button {
                store.isPaused.toggle()
            } label: {
                Image(systemName: store.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .help(store.isPaused ? "Resume clipboard capture" : "Pause clipboard capture")
            .pointerCursor()
        }
        .frame(height: 34)
    }

    private var searchField: some View {
        TextField("Search copied items", text: $store.query)
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(raised)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(
                        searchFocused ? accent : Color.white.opacity(0.14),
                        lineWidth: searchFocused ? 2 : 1
                    )
            }
            .focused($searchFocused)
    }

    private var history: some View {
        Group {
            if store.visibleItems.isEmpty {
                emptyState(
                    store.isPaused
                        ? "Capture is paused. Resume to collect new clipboard text."
                        : store.query.isEmpty
                            ? "Copy something, then press ⌘⇧V to find it here."
                            : "No copied items match this search."
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(store.visibleItems) { item in
                                historyRow(item)
                                    .id(item.id)
                            }
                        }
                    }
                    .onChange(of: state.selectedID) { selectedID in
                        guard let selectedID else { return }
                        withAnimation(.easeOut(duration: 0.10)) {
                            proxy.scrollTo(selectedID, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func historyRow(_ item: HistoryItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                onActivate(item, true)
            } label: {
                Text(item.text.replacingOccurrences(
                    of: "\\s+",
                    with: " ",
                    options: .regularExpression
                ))
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointerCursor()

            PinButton(isPinned: item.isPinned) {
                store.togglePin(item.id)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .frame(minHeight: 64)
        .background(
            state.selectedID == item.id
                ? Color(red: 0.23, green: 0.21, blue: 0.17)
                : raised
        )
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(
                    state.selectedID == item.id ? accent : Color.clear,
                    lineWidth: 2
                )
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func emptyState(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(30)
    }

    private var footer: some View {
        HStack(spacing: 22) {
            Text("↑↓  Navigate")
            Text("Enter  Paste")
            Text("Esc  Close")
            Spacer(minLength: 0)
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 2)
        .padding(.top, 7)
        .frame(height: 34)
        .overlay(alignment: .top) {
            Divider()
        }
    }
}

private struct PinButton: View {
    let isPinned: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: isPinned ? "pin.fill" : "pin")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(
                    isPinned
                        ? Color(red: 0.91, green: 0.67, blue: 0.24)
                        : Color.secondary
                )
                .rotationEffect(.degrees(45))
                .frame(width: 18, height: 18)
                .background(
                    isHovered
                        ? Color(red: 0.25, green: 0.23, blue: 0.18)
                        : Color.clear
                )
                .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .help(isPinned ? "Unpin item" : "Pin item")
        .onHover { isHovered = $0 }
        .pointerCursor()
    }
}

private struct PointerCursorModifier: ViewModifier {
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                guard hovering != isHovering else { return }
                isHovering = hovering
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if isHovering {
                    NSCursor.pop()
                    isHovering = false
                }
            }
    }
}

private extension View {
    func pointerCursor() -> some View {
        modifier(PointerCursorModifier())
    }
}
