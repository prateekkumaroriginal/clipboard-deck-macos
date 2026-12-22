import ClipboardDeckCore
import Foundation

// Ports of the GNOME extension's history and search tests, plus macOS
// shortcut rules. Run with `make test`.

var failures = 0
var checks = 0

func check(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
    checks += 1
    if !condition() {
        failures += 1
        print("  FAIL (line \(line)): \(message)")
    }
}

func test(_ name: String, _ body: () -> Void) {
    print("• \(name)")
    body()
}

final class Recorder {
    var saves = 0
    var removedImages: [HistoryItem] = []
}

func makeStore(_ items: [HistoryItem]) -> (HistoryStore, Recorder) {
    let store = HistoryStore(items: items)
    let recorder = Recorder()
    store.onChange = { recorder.saves += 1 }
    store.onImageUnused = { recorder.removedImages.append($0) }
    store.now = { 1_000_000 }
    return (store, recorder)
}

func entries(
    _ count: Int,
    pinned: Bool = false,
    nickname: String? = nil,
    createdAt: Double? = nil,
    prefix: String = "entry"
) -> [HistoryItem] {
    (0..<count).map { index in
        HistoryItem(
            id: "\(prefix)-\(index)",
            text: "Entry \(prefix) \(index)",
            pinned: pinned,
            createdAt: createdAt ?? Double(count - index),
            nickname: nickname
        )
    }
}

func ids(_ items: [HistoryItem]) -> [String] { items.map(\.id) }

// MARK: History

test("editing a text entry preserves its metadata and schedules a save") {
    var item = entries(1)[0]
    item.pinned = true
    item.nickname = "Saved"
    let (store, recorder) = makeStore([item])

    check(store.setText(item.id, "  First line\nSecond line  ") == "", "edit accepted")
    var expected = item
    expected.text = "  First line\nSecond line  "
    check(store.items == [expected], "metadata preserved")
    check(recorder.saves == 1, "one save")
}

test("invalid text edits leave history intact and skip saving") {
    let list = entries(2)
    let archived = HistoryItem(id: "archived", text: "Archived", deletedAt: 1)
    let image = HistoryItem(id: "image", kind: .image)
    let (store, recorder) = makeStore(list + [archived, image])

    check(!store.setText(list[0].id, "  \n").isEmpty, "blank rejected")
    check(!store.setText(list[0].id, String(repeating: "a", count: 20_001)).isEmpty, "long rejected")
    check(!store.setText(list[0].id, list[1].text).isEmpty, "duplicate rejected")
    check(!store.setText(archived.id, "Replacement").isEmpty, "archived rejected")
    check(!store.setText(image.id, "Replacement").isEmpty, "image rejected")
    check(!store.setText("missing", "Replacement").isEmpty, "missing rejected")
    check(store.item(withID: list[0].id)?.text == list[0].text, "text unchanged")
    check(store.item(withID: "archived")?.text == "Archived", "archived unchanged")
    check(recorder.saves == 0, "no saves")
}

test("nicknamed text and images survive beyond the 200 ordinary entries") {
    let ordinary = entries(201)
    let tagged = entries(201, nickname: "Saved", createdAt: 0, prefix: "tagged")
    let image = HistoryItem(
        id: "image", kind: .image, createdAt: 0, nickname: "Screenshot",
        fileName: "a.png", byteSize: 1024
    )
    let (store, recorder) = makeStore(ordinary + tagged + [image])

    store.prune()

    let kept = Set(ids(store.items))
    check(store.items.count == 402, "402 kept, got \(store.items.count)")
    check(ordinary.prefix(200).allSatisfy { kept.contains($0.id) }, "200 newest ordinary kept")
    check(!kept.contains(ordinary[200].id), "oldest ordinary dropped")
    check(tagged.allSatisfy { kept.contains($0.id) }, "tagged kept")
    check(kept.contains("image"), "image kept")
    check(recorder.removedImages.isEmpty, "no image removed")
}

test("pinned ordinary entries still count toward the limit and keep priority") {
    let ordinary = entries(200)
    let pinned = HistoryItem(id: "pinned", pinned: true, createdAt: 0)
    let tagged = HistoryItem(id: "tagged", pinned: true, createdAt: 0, nickname: "Saved")
    let (store, _) = makeStore(ordinary + [pinned, tagged])

    store.prune()

    let kept = Set(ids(store.items))
    check(store.items.count == 201, "201 kept")
    check(kept.contains("pinned"), "pinned kept")
    check(kept.contains("tagged"), "tagged kept")
    check(!kept.contains(ordinary[199].id), "oldest ordinary dropped")
}

test("clearing a nickname immediately returns the entry to the ordinary limit") {
    let ordinary = entries(200)
    let tagged = HistoryItem(id: "tagged", createdAt: 0, nickname: "Saved")
    let (store, _) = makeStore(ordinary + [tagged])

    store.setNickname("tagged", "   ")

    check(store.items.count == 200, "200 kept")
    check(store.item(withID: "tagged") == nil, "tagged dropped")
}

test("restored nicknamed entries do not displace ordinary history") {
    for restoreAll in [false, true] {
        let ordinary = entries(200)
        let tagged = HistoryItem(id: "tagged", createdAt: 0, nickname: "Saved", deletedAt: 1)
        let (store, _) = makeStore(ordinary + [tagged])

        if restoreAll {
            store.restoreAll()
        } else {
            store.restore("tagged")
        }

        check(store.items.count == 201, "201 kept (restoreAll: \(restoreAll))")
        check(store.item(withID: "tagged") != nil, "tagged restored")
        check(store.archived().isEmpty, "bin empty")
    }
}

test("nicknamed images still obey the image byte limit and archived entries remain separate") {
    let ordinary = entries(200)
    let image = HistoryItem(
        id: "image", kind: .image, createdAt: 2, nickname: "Saved",
        fileName: "big.png", byteSize: 250 * 1024 * 1024
    )
    let overflow = HistoryItem(
        id: "overflow", kind: .image, createdAt: 1, nickname: "Older",
        fileName: "small.png", byteSize: 1
    )
    let archived = HistoryItem(id: "archived", deletedAt: 1)
    let (store, recorder) = makeStore(ordinary + [image, overflow, archived])

    store.prune()

    let kept = Set(ids(store.items))
    check(store.items.count == 202, "202 kept")
    check(kept.contains("image"), "large image kept")
    check(kept.contains("archived"), "archived kept")
    check(!kept.contains("overflow"), "overflow dropped")
    check(ids(recorder.removedImages) == ["overflow"], "overflow file removed")
}

test("adding duplicate text moves it to the top and keeps pin and nickname") {
    let old = HistoryItem(id: "old", text: "same", pinned: true, createdAt: 1, nickname: "n")
    let newer = HistoryItem(id: "newer", text: "other", createdAt: 5)
    let (store, _) = makeStore([newer, old])

    let item = store.add("same")

    check(item.id == "old", "existing entry reused")
    check(item.pinned && item.nickname == "n", "metadata kept")
    check(item.createdAt == 1_000_000, "timestamp refreshed")
    check(store.items.count == 2, "no duplicate")
}

test("a screenshot found late stays below text copied after it was taken") {
    let (store, _) = makeStore([])
    store.add("Copied after") // at 1_000_000
    store.addImage(
        mimeType: "image/png", fileName: "a.png", checksum: "a", byteSize: 1, createdAt: 999_000
    )
    check(store.items.map(\.kind) == [.text, .image], "older screenshot below text")
    store.addImage(
        mimeType: "image/png", fileName: "b.png", checksum: "b", byteSize: 1, createdAt: 1_001_000
    )
    check(store.items.first?.checksum == "b", "newer screenshot on top")
}

test("Recycle Bin entries expire after seven days and free unused images") {
    let day = HistoryLimits.dayMilliseconds
    let fresh = HistoryItem(id: "fresh", text: "a", deletedAt: 10 * day)
    let expired = HistoryItem(
        id: "expired", kind: .image, deletedAt: 2 * day, fileName: "x.png"
    )
    let shared = HistoryItem(
        id: "shared", kind: .image, deletedAt: 2 * day, fileName: "y.png"
    )
    let keeper = HistoryItem(id: "keeper", kind: .image, fileName: "y.png")
    let (store, recorder) = makeStore([fresh, expired, shared, keeper])

    check(store.nextArchiveExpiry() == 9 * day, "next expiry")
    check(store.purgeExpired(now: 9 * day), "purged")
    check(Set(ids(store.items)) == ["fresh", "keeper"], "expired removed")
    check(ids(recorder.removedImages) == ["expired"], "only unreferenced file removed")
    check(
        archiveExpiryLabel(deletedAt: 0, now: day * 1.5) == "Archived 1 day ago · Deletes in 6 days",
        "expiry label"
    )
}

test("ordering puts pinned entries first and archived entries in the bin") {
    let items = [
        HistoryItem(id: "a", createdAt: 3),
        HistoryItem(id: "b", pinned: true, createdAt: 1),
        HistoryItem(id: "c", createdAt: 2, deletedAt: 5),
        HistoryItem(id: "d", createdAt: 4, deletedAt: 9),
    ]
    let (store, _) = makeStore(items)
    check(ids(store.ordered()) == ["b", "a"], "ordered")
    check(ids(store.archived()) == ["d", "c"], "archived")
}

test("serialization round-trips and reads the earlier macOS format") {
    let items = [
        HistoryItem(id: "t", text: "hello", pinned: true, createdAt: 5, nickname: "hi"),
        HistoryItem(
            id: "i", kind: .image, createdAt: 6, deletedAt: 7,
            mimeType: "image/png", fileName: "abc.png", checksum: "abc", byteSize: 3
        ),
    ]
    let (store, _) = makeStore(items)
    let decoded = HistoryStore.deserialize(store.serialized(), imageExists: { _ in true })
    check(decoded == items, "round trip")

    let missing = HistoryStore.deserialize(store.serialized(), imageExists: { _ in false })
    check(ids(missing) == ["t"], "missing image skipped")

    let unsafe = Data(#"[{"type":"image","fileName":"../x.png","mimeType":"image/png","checksum":"c"}]"#.utf8)
    check(HistoryStore.deserialize(unsafe, imageExists: { _ in true }).isEmpty, "path traversal rejected")

    let legacy = Data(#"[{"id":"L","text":"old","isPinned":true,"createdAt":1}]"#.utf8)
    let migrated = HistoryStore.deserialize(legacy, imageExists: { _ in true })
    check(migrated.count == 1 && migrated[0].pinned, "legacy pin")
    check(migrated.first?.createdAt == 978_307_201_000, "legacy date")
}

// MARK: Search

let searchItems = [
    HistoryItem(id: "content-first", text: "Send the project update"),
    HistoryItem(id: "tag-second", text: "Unrelated", nickname: "project"),
    HistoryItem(id: "tag-third", kind: .image, nickname: "project image"),
    HistoryItem(id: "unmatched", text: "Buy milk", nickname: "personal"),
]

test("plain searches preserve the existing result order") {
    check(
        ids(filterItems(searchItems, query: "project")) ==
            ["content-first", "tag-second", "tag-third"],
        "plain order"
    )
}

test("a leading hash puts nickname matches before content matches") {
    check(
        ids(filterItems(searchItems, query: "#project")) ==
            ["tag-second", "tag-third", "content-first"],
        "tag order"
    )
}

test("a hash by itself puts every tagged item first") {
    check(
        ids(filterItems(searchItems, query: "#")) ==
            ["tag-second", "tag-third", "unmatched", "content-first"],
        "hash only"
    )
}

test("screenshots match the word screenshot") {
    check(ids(filterItems(searchItems, query: "SCREENSHOT")) == ["tag-third"], "image search")
}

// MARK: Shortcuts

test("shortcut recorder rejects reserved, typing, and duplicate keys") {
    let defaults = Dictionary(
        uniqueKeysWithValues: ShortcutAction.all.map { ($0.id, $0.defaultShortcut) }
    )
    func validate(_ code: Int, _ mods: ShortcutModifiers, _ key: String, typing: Bool = false,
                  for action: ShortcutActionID = .pin) -> String? {
        ShortcutRules.validate(
            KeyShortcut(keyCode: code, modifiers: mods, key: key),
            isTypingKey: typing, for: action, current: defaults
        )
    }

    check(validate(KeyCode.downArrow, [], "↓") == "Arrow navigation and Escape stay available.", "arrows")
    check(validate(0, [], "A", typing: true) == "Use ⌘, ⌃, or ⌥ with typing keys.", "typing")
    check(validate(0, [.shift], "A", typing: true) != nil, "shift typing")
    check(validate(0, [.command], "A", typing: true) == nil, "⌘A ok")
    check(validate(KeyCode.returnKey, [], "Return") == "Already used for “Paste selected item”.", "return")
    check(validate(KeyCode.keypadEnter, [], "Enter") != nil, "keypad enter")
    check(validate(KeyCode.forwardDelete, [], "⌦") == "Already used for “Move to Recycle Bin”.", "delete")
    check(validate(KeyCode.f2, [], "F2") == "Already used for “Edit selected text”.", "f2")
    check(validate(KeyCode.n, [.command], "N") == "Already used for “Add or edit nickname”.", "dup")
    check(validate(KeyCode.p, [.command], "P") == nil, "own shortcut ok")
    check(validate(KeyCode.v, [.command, .shift], "V", for: .copy) != nil, "global dup")
    check(validate(99, [], "") == "That key cannot be used as a shortcut.", "unnamed")
    check(
        ShortcutAction.action(.open).defaultShortcut.tokens == ["⇧", "⌘", "V"],
        "token order"
    )
}

print("\n\(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
