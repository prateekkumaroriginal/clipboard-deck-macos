import AppKit
import ClipboardDeckCore
import SwiftUI

private final class FocusReportingTextField: NSTextField {
    var onFocus: (() -> Void)?

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            onFocus?()
            if let editor = currentEditor() as? NSTextView {
                editor.insertionPointColor = NSColor(hex: 0xf2f2f6)
                editor.selectedTextAttributes = [
                    .backgroundColor: Palette.selection,
                    .foregroundColor: NSColor.white,
                ]
            }
        }
        return accepted
    }
}

/// Single-line field used for search and nicknames.
struct DeckTextField: NSViewRepresentable {
    enum Role {
        case search
        case nickname
    }

    @ObservedObject var deck: Deck
    let role: Role
    @Binding var text: String
    let placeholder: String
    var fontSize: CGFloat = 14
    var maxLength: Int?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = FocusReportingTextField()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: fontSize)
        field.textColor = NSColor(hex: 0xf2f2f6)
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.lineBreakMode = .byClipping
        field.usesSingleLineMode = true
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: NSColor(hex: 0x8d8f99),
                .font: NSFont.systemFont(ofSize: fontSize),
            ]
        )
        field.setAccessibilityLabel(placeholder)
        field.delegate = context.coordinator
        field.stringValue = text
        let role = role
        let deck = deck
        field.onFocus = { [weak deck] in
            deck?.fieldBecameFocused(role == .search ? .search : .nickname)
        }
        switch role {
        case .search: deck.searchField = field
        case .nickname: deck.nicknameField = field
        }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: DeckTextField

        init(_ parent: DeckTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            var value = field.stringValue
            if let maxLength = parent.maxLength, value.count > maxLength {
                value = String(value.prefix(maxLength))
                field.stringValue = value
            }
            parent.text = value
        }
    }
}

/// Multi-line editor for the "Edit clipboard text" dialog.
struct DeckTextView: NSViewRepresentable {
    @ObservedObject var deck: Deck

    func makeCoordinator() -> Coordinator {
        Coordinator(deck: deck)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.borderType = .noBorder

        let textView = scrollView.documentView as! NSTextView
        textView.drawsBackground = false
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = .systemFont(ofSize: 13)
        textView.textColor = NSColor(hex: 0xf2f2f6)
        textView.insertionPointColor = NSColor(hex: 0xf2f2f6)
        textView.selectedTextAttributes = [
            .backgroundColor: Palette.selection,
            .foregroundColor: NSColor.white,
        ]
        textView.textContainerInset = NSSize(width: 6, height: 8)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.setAccessibilityLabel("Clipboard text")
        textView.string = deck.textEdit?.draft ?? ""
        textView.delegate = context.coordinator
        deck.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {}

    final class Coordinator: NSObject, NSTextViewDelegate {
        let deck: Deck

        init(deck: Deck) {
            self.deck = deck
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            MainActor.assumeIsolated {
                deck.textEdit?.draft = textView.string
                deck.textEdit?.error = nil
            }
        }

        func textView(
            _ textView: NSTextView,
            shouldChangeTextIn range: NSRange,
            replacementString: String?
        ) -> Bool {
            guard let replacementString else { return true }
            let current = textView.string as NSString
            let result = current.replacingCharacters(in: range, with: replacementString)
            if result.count > HistoryLimits.maxItemCharacters {
                MainActor.assumeIsolated {
                    deck.textEdit?.error = HistoryLimits.textLengthError
                }
                return false
            }
            return true
        }
    }
}
