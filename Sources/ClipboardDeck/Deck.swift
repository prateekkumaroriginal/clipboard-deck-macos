import AppKit
import ClipboardDeckCore
import Combine
import ServiceManagement
import SwiftUI

/// The Clipboard Deck popup: one full-screen overlay window that holds the
/// history popup, Help guide, Settings, dialogs, and tooltips.
@MainActor
final class Deck: ObservableObject {
    enum Focus {
        case search
        case nickname
        case textEditor
        case none
    }

    enum ConfirmButton {
        case cancel
        case delete
    }

    struct TextEditSession {
        let id: String
        var draft: String
        var error: String?
    }

    struct RecorderState {
        let action: ShortcutAction
        var shown: KeyShortcut?
        var candidate: KeyShortcut?
        var error: String?
    }

    struct Tooltip: Equatable {
        let owner: String
        let text: String
        let anchor: CGRect
    }

    let library: ClipboardLibrary
    let shortcuts: ShortcutSettings

    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            selectedIndex = 0
            render()
        }
    }
    @Published var selectedIndex = 0
    @Published private(set) var visibleItems: [HistoryItem] = []
    @Published private(set) var showTrash = false
    @Published private(set) var showHelp = false
    @Published private(set) var showSettings = false
    @Published private(set) var editingNicknameID: String?
    @Published var nicknameDraft = ""
    @Published var textEdit: TextEditSession?
    @Published private(set) var clearConfirmVisible = false
    @Published var confirmFocus: ConfirmButton = .cancel
    @Published private(set) var recorder: RecorderState?
    @Published private(set) var tooltip: Tooltip?
    @Published private(set) var focus: Focus = .search
    @Published private(set) var hoveredRowID: String?
    @Published private(set) var screenSize = CGSize(width: 1440, height: 900)
    @Published private(set) var overlayOpacity: Double = 0
    @Published private(set) var popupScale: CGFloat = 1
    /// Changes when keyboard navigation should scroll the selection into view.
    @Published private(set) var scrollTarget: String?
    /// Identifies the current opening, so the list starts at the top each time.
    @Published private(set) var openCount = 0
    @Published private(set) var accessibilityTrusted = PasteController.hasAccessibilityPermission
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published private(set) var loginItemError: String?

    private(set) var isOpen = false
    private var previousApplication: NSRunningApplication?
    private var pointerOwners = Set<String>()
    private var showingPointingHand = false
    private var permissionTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var observers: [NSObjectProtocol] = []

    weak var searchField: NSTextField?
    weak var nicknameField: NSTextField?
    weak var textView: NSTextView?

    private lazy var panel: DeckPanel = {
        let panel = DeckPanel(deck: self)
        panel.contentView = NSHostingView(rootView: DeckRootView(deck: self))
        return panel
    }()

    init(library: ClipboardLibrary, shortcuts: ShortcutSettings) {
        self.library = library
        self.shortcuts = shortcuts

        library.$revision
            .combineLatest(library.$isPaused)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.refresh() }
            }
            .store(in: &cancellables)
        shortcuts.objectWillChange
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)

        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.close() }
        })
    }

    var layout: DeckLayout {
        DeckLayout(size: screenSize, showHelp: showHelp)
    }

    var isModalLayerVisible: Bool {
        clearConfirmVisible || recorder != nil || textEdit != nil
    }

    // MARK: Opening and closing

    func toggle() {
        isOpen ? close() : open()
    }

    /// Called by the global shortcut.
    func shortcutPressed() {
        guard recorder == nil else { return }
        toggle()
    }

    func open(settings: Bool = false) {
        if isOpen {
            if settings { setSettingsVisible(true) }
            return
        }

        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApplication = frontmost
        }

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        editingNicknameID = nil
        showTrash = false
        showHelp = false
        showSettings = false
        recorder = nil
        clearConfirmVisible = false
        textEdit = nil
        tooltip = nil
        hoveredRowID = nil
        query = ""
        selectedIndex = 0
        scrollTarget = nil
        openCount += 1
        screenSize = frame.size
        isOpen = true
        render()

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        overlayOpacity = 0
        popupScale = reduceMotion ? 1 : 0.98

        panel.setFrame(frame, display: true)
        // A non-activating panel takes keyboard focus while the previous
        // app stays frontmost, so focus returns to it predictably.
        panel.makeKeyAndOrderFront(nil)
        setFocus(.search)

        withAnimation(.easeOut(duration: 0.16)) {
            overlayOpacity = 1
            popupScale = 1
        }
        if settings {
            setSettingsVisible(true)
        }
    }

    func close(animated: Bool = true) {
        guard isOpen else { return }
        isOpen = false
        editingNicknameID = nil
        showHelp = false
        showSettings = false
        recorder = nil
        clearConfirmVisible = false
        textEdit = nil
        tooltip = nil
        hoveredRowID = nil
        pointerOwners.removeAll()
        stopPermissionPolling()
        if showingPointingHand {
            NSCursor.arrow.set()
            showingPointingHand = false
        }

        let panel = panel
        if NSApp.isActive {
            PasteController.activate(previousApplication)
        }
        if animated {
            withAnimation(.easeOut(duration: 0.11)) {
                overlayOpacity = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { [weak self] in
                guard let self, !self.isOpen else { return }
                panel.orderOut(nil)
            }
        } else {
            overlayOpacity = 0
            panel.orderOut(nil)
        }
    }

    func screenLocked() {
        close(animated: false)
    }

    func panelResignedKey() {
        // The window loses key status when another app takes focus.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isOpen, !self.panel.isKeyWindow else { return }
            self.close()
        }
    }

    // MARK: Rendering

    private func refresh() {
        guard isOpen else { return }
        render()
    }

    func render() {
        let source = showTrash ? library.store.archived() : library.store.ordered()
        var items = filterItems(source, query: query)
        if !showTrash && library.isPaused {
            items = []
        }
        visibleItems = items
        if items.isEmpty {
            selectedIndex = -1
        } else {
            selectedIndex = min(max(0, selectedIndex), items.count - 1)
        }
    }

    var emptyText: String {
        let hasQuery = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if showTrash {
            return hasQuery
                ? "No archived items match this search."
                : "Recycle Bin is empty. Archived items stay here for seven days."
        }
        if library.isPaused {
            return "Capture is paused. Your saved history is still available after you resume."
        }
        return hasQuery
            ? "No copied items match this search."
            : "Copy something, then use your configured shortcut to find it here."
    }

    var title: String {
        showTrash ? "Clipboard Deck — Recycle Bin" : "Clipboard Deck"
    }

    var selectedItem: HistoryItem? {
        visibleItems.indices.contains(selectedIndex) ? visibleItems[selectedIndex] : nil
    }

    var canClear: Bool { !library.store.ordered().isEmpty }
    var canRestoreAll: Bool { !library.store.archived().isEmpty }

    func imageURL(for item: HistoryItem) -> URL? {
        library.imageURL(for: item)
    }

    // MARK: Focus

    func setFocus(_ newFocus: Focus) {
        focus = newFocus
        DispatchQueue.main.async { [weak self] in self?.applyFocus() }
    }

    /// Records focus changes made by clicking a field.
    func fieldBecameFocused(_ field: Focus) {
        focus = field
    }

    private func applyFocus() {
        guard isOpen else { return }
        switch focus {
        case .search:
            focusField(searchField)
        case .nickname:
            focusField(nicknameField)
        case .textEditor:
            guard let textView else { return }
            panel.makeFirstResponder(textView)
            textView.setSelectedRange(NSRange(location: 0, length: 0))
            textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        case .none:
            panel.makeFirstResponder(nil)
        }
    }

    private func focusField(_ field: NSTextField?) {
        guard let field else { return }
        if let editor = field.currentEditor(), panel.firstResponder === editor {
            return
        }
        panel.makeFirstResponder(field)
        if let editor = field.currentEditor() as? NSTextView {
            editor.insertionPointColor = NSColor(hex: 0xf2f2f6)
            editor.selectedTextAttributes = [
                .backgroundColor: Palette.selection,
                .foregroundColor: NSColor.white,
            ]
            let end = (field.stringValue as NSString).length
            editor.setSelectedRange(NSRange(location: end, length: 0))
        }
    }

    // MARK: Pointer and tooltips

    func setPointer(_ owner: String, _ hovering: Bool) {
        if hovering {
            pointerOwners.insert(owner)
        } else {
            pointerOwners.remove(owner)
        }
        updateCursor(at: nil)
    }

    /// Uses the pointing hand over clickable controls and the backdrop.
    func updateCursor(at windowPoint: NSPoint?) {
        guard isOpen else { return }
        var wantsHand = !pointerOwners.isEmpty
        if !wantsHand, let windowPoint, !isModalLayerVisible {
            let point = CGPoint(x: windowPoint.x, y: screenSize.height - windowPoint.y)
            let layout = layout
            let surfaces = showSettings
                ? [layout.settings]
                : (showHelp ? [layout.popup, layout.help] : [layout.popup])
            wantsHand = !surfaces.contains { $0.contains(point) }
        }
        if wantsHand {
            NSCursor.pointingHand.set()
        } else if showingPointingHand {
            NSCursor.arrow.set()
        }
        showingPointingHand = wantsHand
    }

    func showTooltip(owner: String, text: String, anchor: CGRect) {
        guard isOpen, !text.isEmpty else { return }
        tooltip = Tooltip(owner: owner, text: text, anchor: anchor)
    }

    func hideTooltip(owner: String? = nil) {
        if owner == nil || tooltip?.owner == owner {
            tooltip = nil
        }
    }

    func setRowHover(_ id: String, _ hovering: Bool) {
        if hovering {
            hoveredRowID = id
        } else if hoveredRowID == id {
            hoveredRowID = nil
        }
    }

    // MARK: Header actions

    func togglePause() {
        library.isPaused.toggle()
        render()
        setFocus(.search)
    }

    func toggleTrash() {
        showTrash.toggle()
        selectedIndex = 0
        render()
        setFocus(.search)
    }

    func setHelpVisible(_ visible: Bool) {
        showHelp = visible
        setFocus(visible ? .none : .search)
    }

    func setSettingsVisible(_ visible: Bool) {
        hideTooltip()
        pointerOwners.removeAll()
        updateCursor(at: nil)
        if visible && showHelp {
            showHelp = false
        }
        showSettings = visible
        if visible {
            refreshSystemStatus()
            startPermissionPolling()
            setFocus(.none)
        } else {
            stopPermissionPolling()
            render()
            setFocus(.search)
        }
    }

    func showClearConfirmation() {
        guard canClear else { return }
        confirmFocus = .cancel
        clearConfirmVisible = true
        setFocus(.none)
    }

    func hideClearConfirmation() {
        clearConfirmVisible = false
        setFocus(.search)
    }

    func confirmClearHistory() {
        clearConfirmVisible = false
        library.store.archiveAll()
        editingNicknameID = nil
        selectedIndex = 0
        render()
        setFocus(.search)
    }

    func restoreAll() {
        library.store.restoreAll()
        selectedIndex = 0
        render()
        setFocus(.search)
    }

    // MARK: Item actions

    func archive(_ item: HistoryItem) {
        library.store.archive(item.id)
        render()
        setFocus(.search)
    }

    func restore(_ item: HistoryItem) {
        library.store.restore(item.id)
        render()
        setFocus(.search)
    }

    func deletePermanently(_ item: HistoryItem) {
        library.store.delete(item.id)
        render()
        setFocus(.search)
    }

    func togglePin(_ item: HistoryItem) {
        library.store.togglePinned(item.id)
        render()
        setFocus(.search)
    }

    func startNicknameEdit(_ item: HistoryItem) {
        editingNicknameID = item.id
        nicknameDraft = item.nickname ?? ""
        setFocus(.nickname)
    }

    func finishNicknameEdit(save: Bool) {
        guard let id = editingNicknameID else { return }
        if save {
            library.store.setNickname(id, nicknameDraft)
        }
        editingNicknameID = nil
        render()
        setFocus(.search)
    }

    func startTextEdit(_ item: HistoryItem) {
        finishNicknameEdit(save: false)
        hideTooltip()
        textEdit = TextEditSession(id: item.id, draft: item.text)
        setFocus(.textEditor)
    }

    func finishTextEdit(save: Bool) {
        guard let session = textEdit else { return }
        if save {
            let error = library.store.setText(session.id, session.draft)
            if !error.isEmpty {
                textEdit?.error = error
                setFocus(.textEditor)
                return
            }
        }
        textEdit = nil
        render()
        if let index = visibleItems.firstIndex(where: { $0.id == session.id }) {
            selectedIndex = index
            scrollTarget = session.id
        }
        setFocus(.search)
    }

    func activate(_ item: HistoryItem, paste: Bool) {
        let target = previousApplication
        // Hide at once: while the panel fades it still has keyboard focus,
        // and the paste key press would land in its own search field.
        close(animated: false)
        if item.kind == .image {
            if Self.isTerminal(target), let url = library.imageURL(for: item) {
                library.copyText(url.path)
            } else if library.copyImage(item) {
                library.store.promote(item.id)
            } else {
                Toast.show("The saved screenshot is no longer available.")
                return
            }
        } else {
            library.store.add(item.text)
            library.copyText(item.text)
        }
        if paste {
            PasteController.schedulePaste(into: target)
        }
    }

    /// Terminals cannot accept image data, so they receive the file path.
    static func isTerminal(_ application: NSRunningApplication?) -> Bool {
        let identity = [application?.bundleIdentifier, application?.localizedName]
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()
        let pattern = "terminal|iterm|kitty|alacritty|wezterm|ghostty|foot|terminator|tilix|xterm|hyper|warp"
        return identity.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: Settings

    func openRecorder(_ action: ShortcutAction) {
        let current = shortcuts.shortcut(action.id)
        recorder = RecorderState(action: action, shown: current, candidate: current, error: nil)
    }

    func closeRecorder() {
        recorder = nil
    }

    func commitRecorder() {
        guard let recorder, let candidate = recorder.candidate else { return }
        shortcuts.set(recorder.action.id, candidate)
        self.recorder = nil
    }

    var editShortcutConflict: Bool {
        ShortcutAction.all.contains { action in
            !action.isGlobal &&
                shortcuts.shortcut(action.id).map {
                    $0.keyCode == KeyCode.f2 && $0.modifiers.isEmpty
                } == true
        }
    }

    /// Shortcut rows for the Help guide.
    var shortcutDefinitions: [([String], String)] {
        var rows: [([String], String)] = []
        if let open = shortcuts.shortcut(.open) {
            rows.append((open.tokens, "Open Clipboard Deck"))
        }
        rows.append((["Return"], "Paste selected item"))
        for (id, title) in [
            (ShortcutActionID.copy, "Copy without pasting"),
            (.pin, "Pin or unpin item"),
            (.nickname, "Add or edit nickname"),
        ] {
            if let shortcut = shortcuts.shortcut(id) {
                rows.append((shortcut.tokens, title))
            }
        }
        rows.append((["F2"], "Edit selected text"))
        rows.append((["⌦"], "Move item to Recycle Bin"))
        rows.append((["↑", "↓"], "Move through history"))
        rows.append((["Esc"], "Close this panel or Deck"))
        return rows
    }

    func refreshSystemStatus() {
        accessibilityTrusted = PasteController.hasAccessibilityPermission
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemError = nil
        } catch {
            loginItemError = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func grantAccessibility() {
        PasteController.openAccessibilitySettings()
    }

    private func startPermissionPolling() {
        stopPermissionPolling()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { self?.refreshSystemStatus() }
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
    }

    private func stopPermissionPolling() {
        permissionTimer?.invalidate()
        permissionTimer = nil
    }

    // MARK: Keyboard

    /// Handles a key press before text fields see it. Returns true when used.
    func handleKey(_ event: NSEvent) -> Bool {
        guard isOpen else { return false }
        let keyCode = Int(event.keyCode)
        let modifiers = KeyNames.modifiers(of: event)
        let isReturn = KeyCode.isReturn(keyCode)

        if textEdit != nil {
            if keyCode == KeyCode.escape {
                finishTextEdit(save: false)
                return true
            }
            if isReturn && modifiers == [.command] {
                finishTextEdit(save: true)
                return true
            }
            return false
        }

        if recorder != nil {
            recorderKeyPress(event)
            return true
        }

        if focus == .nickname && editingNicknameID != nil {
            if isReturn {
                finishNicknameEdit(save: true)
                return true
            }
            if keyCode == KeyCode.escape {
                finishNicknameEdit(save: false)
                return true
            }
        }

        if keyCode == KeyCode.escape {
            if clearConfirmVisible {
                hideClearConfirmation()
            } else if showHelp {
                setHelpVisible(false)
            } else if showSettings {
                setSettingsVisible(false)
            } else {
                close()
            }
            return true
        }

        if showSettings {
            return false
        }

        if clearConfirmVisible {
            switch keyCode {
            case KeyCode.tab, KeyCode.leftArrow, KeyCode.rightArrow:
                confirmFocus = confirmFocus == .cancel ? .delete : .cancel
            case KeyCode.returnKey, KeyCode.keypadEnter, KeyCode.space:
                confirmFocus == .cancel ? hideClearConfirmation() : confirmClearHistory()
            default:
                break
            }
            return true
        }

        if keyCode == KeyCode.f2 && modifiers.isEmpty,
           let item = selectedItem, item.kind == .text, !showTrash, !library.isPaused {
            startTextEdit(item)
            return true
        }

        if keyCode == KeyCode.upArrow || keyCode == KeyCode.downArrow {
            guard !visibleItems.isEmpty else { return true }
            let delta = keyCode == KeyCode.downArrow ? 1 : -1
            selectedIndex = (selectedIndex + delta + visibleItems.count) % visibleItems.count
            scrollTarget = visibleItems[selectedIndex].id
            return true
        }

        if shortcuts.matches(event, .copy) {
            if let item = selectedItem, !showTrash {
                activate(item, paste: false)
            }
            return true
        }

        if isReturn && modifiers.isEmpty {
            if let item = selectedItem, !showTrash {
                activate(item, paste: true)
            }
            return true
        }

        if keyCode == KeyCode.forwardDelete && modifiers.isEmpty && focus != .nickname {
            if let item = selectedItem {
                showTrash ? deletePermanently(item) : archive(item)
            }
            return true
        }

        if shortcuts.matches(event, .pin) {
            if let item = selectedItem, !showTrash {
                togglePin(item)
            }
            return true
        }

        if shortcuts.matches(event, .nickname) {
            if let item = selectedItem, !showTrash {
                startNicknameEdit(item)
            }
            return true
        }

        return false
    }

    private func recorderKeyPress(_ event: NSEvent) {
        guard var state = recorder else { return }
        if Int(event.keyCode) == KeyCode.escape {
            closeRecorder()
            return
        }
        let shortcut = KeyNames.shortcut(from: event)
        var current: [ShortcutActionID: KeyShortcut] = [:]
        for action in ShortcutAction.all {
            current[action.id] = shortcuts.shortcut(action.id)
        }
        let error = ShortcutRules.validate(
            shortcut,
            isTypingKey: KeyNames.isTypingKey(event),
            for: state.action.id,
            current: current
        )
        state.shown = shortcut
        state.candidate = error == nil ? shortcut : nil
        state.error = error
        recorder = state
    }
}

/// Borderless full-screen window that routes keys to the Deck first.
final class DeckPanel: NSPanel {
    private weak var deck: Deck?

    init(deck: Deck) {
        self.deck = deck
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isReleasedWhenClosed = false
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
        becomesKeyOnlyIfNeeded = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if MainActor.assumeIsolated({ deck?.handleKey(event) }) == true {
            return true
        }
        if super.performKeyEquivalent(with: event) {
            return true
        }
        return performEditingShortcut(event)
    }

    /// The app is usually inactive while the panel is key, so the Edit
    /// menu may not see ⌘X, ⌘C, ⌘V, ⌘A, or ⌘Z. Send them directly.
    private func performEditingShortcut(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased()
        let action: Selector?
        switch (flags, key) {
        case ([.command], "x"): action = #selector(NSText.cut(_:))
        case ([.command], "c"): action = #selector(NSText.copy(_:))
        case ([.command], "v"): action = #selector(NSText.paste(_:))
        case ([.command], "a"): action = #selector(NSText.selectAll(_:))
        case ([.command], "z"): action = Selector(("undo:"))
        case ([.command, .shift], "z"): action = Selector(("redo:"))
        default: action = nil
        }
        guard let action else { return false }
        return NSApp.sendAction(action, to: nil, from: self)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown,
           MainActor.assumeIsolated({ deck?.handleKey(event) }) == true {
            return
        }
        super.sendEvent(event)
        if event.type == .mouseMoved {
            MainActor.assumeIsolated { deck?.updateCursor(at: event.locationInWindow) }
        }
    }

    override func resignKey() {
        super.resignKey()
        MainActor.assumeIsolated { deck?.panelResignedKey() }
    }

    override func cancelOperation(_ sender: Any?) {}
}
