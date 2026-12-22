import Foundation

/// Bounded clipboard history with nicknames, pins, and a seven-day Recycle Bin.
///
/// The store is pure state: persistence and image files are handled by the
/// app through `onChange` and `onImageUnused`.
public final class HistoryStore {
    public var items: [HistoryItem]

    /// Called whenever the history should be saved.
    public var onChange: () -> Void = {}
    /// Called when no remaining entry references an image file.
    public var onImageUnused: (HistoryItem) -> Void = { _ in }
    public var now: () -> Double = { Date().timeIntervalSince1970 * 1000 }
    public var makeID: () -> String = { UUID().uuidString.lowercased() }

    public init(items: [HistoryItem] = []) {
        self.items = items
    }

    public func item(withID id: String) -> HistoryItem? {
        items.first { $0.id == id }
    }

    // MARK: Capture

    @discardableResult
    public func add(_ rawText: String) -> HistoryItem {
        let text = String(rawText.prefix(HistoryLimits.maxItemCharacters))
        var item: HistoryItem
        if let index = items.firstIndex(where: { $0.kind == .text && $0.text == text }) {
            item = items.remove(at: index)
        } else {
            item = HistoryItem(id: makeID(), kind: .text, text: text)
        }
        item.createdAt = now()
        items.insert(item, at: 0)
        prune()
        onChange()
        return item
    }

    @discardableResult
    public func addImage(
        mimeType: String,
        fileName: String,
        checksum: String,
        byteSize: Int,
        createdAt: Double? = nil
    ) -> HistoryItem {
        var item: HistoryItem
        if let index = items.firstIndex(where: {
            $0.kind == .image && $0.checksum == checksum
        }) {
            item = items.remove(at: index)
        } else {
            item = HistoryItem(id: makeID(), kind: .image, checksum: checksum)
        }
        item.mimeType = mimeType
        item.fileName = fileName
        item.byteSize = byteSize
        // Pruning sorts by date, so an earlier capture lands below newer copies.
        item.createdAt = createdAt ?? now()
        items.insert(item, at: 0)
        prune()
        onChange()
        return item
    }

    /// Moves an entry to the top of its group, as copying it again would.
    public func promote(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }),
              !items[index].isArchived else { return }
        var item = items.remove(at: index)
        item.createdAt = now()
        items.insert(item, at: 0)
        prune()
        onChange()
    }

    // MARK: Editing

    public func togglePinned(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].pinned.toggle()
        onChange()
    }

    public func setNickname(_ id: String, _ rawNickname: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let nickname = String(
            rawNickname
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(HistoryLimits.maxNicknameCharacters)
        )
        items[index].nickname = nickname.isEmpty ? nil : nickname
        prune()
        onChange()
    }

    /// Replaces a text entry's content. Returns an error message, or "".
    public func setText(_ id: String, _ text: String) -> String {
        guard let index = items.firstIndex(where: { $0.id == id }),
              items[index].kind == .text,
              !items[index].isArchived else {
            return "This item is no longer available to edit."
        }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter some text before saving."
        }
        if text.count > HistoryLimits.maxItemCharacters {
            return HistoryLimits.textLengthError
        }
        if text == items[index].text {
            return ""
        }
        if items.contains(where: { $0.kind == .text && $0.text == text }) {
            return "An item with this text already exists."
        }
        items[index].text = text
        onChange()
        return ""
    }

    // MARK: Recycle Bin

    public func archive(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }),
              !items[index].isArchived else { return }
        items[index].deletedAt = now()
        onChange()
    }

    public func archiveAll() {
        let deletedAt = now()
        var changed = false
        for index in items.indices where !items[index].isArchived {
            items[index].deletedAt = deletedAt
            changed = true
        }
        if changed {
            onChange()
        }
    }

    public func restore(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }),
              items[index].isArchived else { return }
        items[index].deletedAt = nil
        prune()
        onChange()
    }

    public func restoreAll() {
        var changed = false
        for index in items.indices where items[index].isArchived {
            items[index].deletedAt = nil
            changed = true
        }
        guard changed else { return }
        prune()
        onChange()
    }

    /// Permanently deletes an entry.
    public func delete(_ id: String) {
        guard let item = item(withID: id) else { return }
        items.removeAll { $0.id == id }
        if item.kind == .image {
            deleteImageIfUnused(item)
        }
        onChange()
    }

    /// Active entries: pinned first, then newest first.
    public func ordered() -> [HistoryItem] {
        items.filter { !$0.isArchived }.sorted { a, b in
            if a.pinned != b.pinned {
                return a.pinned
            }
            return a.createdAt > b.createdAt
        }
    }

    /// Recycle Bin entries, most recently archived first.
    public func archived() -> [HistoryItem] {
        items.filter(\.isArchived).sorted {
            ($0.deletedAt ?? 0) > ($1.deletedAt ?? 0)
        }
    }

    @discardableResult
    public func purgeExpired(now currentTime: Double? = nil) -> Bool {
        let time = currentTime ?? now()
        let expired = items.filter {
            $0.isArchived &&
                ($0.deletedAt ?? 0) + HistoryLimits.archiveRetentionMilliseconds <= time
        }
        guard !expired.isEmpty else { return false }

        let expiredIDs = Set(expired.map(\.id))
        items.removeAll { expiredIDs.contains($0.id) }
        for item in expired where item.kind == .image {
            deleteImageIfUnused(item)
        }
        onChange()
        return true
    }

    public func nextArchiveExpiry() -> Double? {
        archived()
            .compactMap(\.deletedAt)
            .map { $0 + HistoryLimits.archiveRetentionMilliseconds }
            .min()
    }

    // MARK: Limits

    /// Keeps at most 200 entries without nicknames and 250 MiB of images.
    /// Pinned entries keep priority but still count toward the limit.
    public func prune() {
        let archived = items.filter(\.isArchived)
        let active = items.filter { !$0.isArchived }
        let ordered =
            active.filter(\.pinned).sorted { $0.createdAt > $1.createdAt } +
            active.filter { !$0.pinned }.sorted { $0.createdAt > $1.createdAt }

        var kept: [HistoryItem] = []
        var removedImages: [HistoryItem] = []
        var ordinaryCount = 0
        var imageBytes = 0

        for item in ordered {
            let nextImageBytes = imageBytes + (item.kind == .image ? item.byteSize : 0)
            if (item.nickname == nil && ordinaryCount >= HistoryLimits.historyLimit) ||
                nextImageBytes > HistoryLimits.imageCacheLimit {
                if item.kind == .image {
                    removedImages.append(item)
                }
                continue
            }
            kept.append(item)
            if item.nickname == nil {
                ordinaryCount += 1
            }
            imageBytes = nextImageBytes
        }

        items = kept + archived
        for item in removedImages {
            deleteImageIfUnused(item)
        }
    }

    private func deleteImageIfUnused(_ item: HistoryItem) {
        let shared = items.contains {
            $0.id != item.id && $0.kind == .image && $0.fileName == item.fileName
        }
        if !shared {
            onImageUnused(item)
        }
    }

    // MARK: Serialization

    public func serialized() -> Data {
        let objects: [[String: Any]] = items.map { item in
            var object: [String: Any] = [
                "id": item.id,
                "type": item.kind.rawValue,
                "pinned": item.pinned,
                "createdAt": item.createdAt,
            ]
            if item.kind == .text {
                object["text"] = item.text
            } else {
                object["mimeType"] = item.mimeType ?? ""
                object["fileName"] = item.fileName ?? ""
                object["checksum"] = item.checksum ?? ""
                object["byteSize"] = item.byteSize
            }
            if let nickname = item.nickname {
                object["nickname"] = nickname
            }
            if let deletedAt = item.deletedAt {
                object["deletedAt"] = deletedAt
            }
            return object
        }
        return (try? JSONSerialization.data(withJSONObject: objects)) ?? Data("[]".utf8)
    }

    /// Reads saved history, skipping malformed entries and missing images.
    /// Also reads the earlier macOS format (`isPinned`, reference-date seconds).
    public static func deserialize(
        _ data: Data,
        imageExists: (String) -> Bool,
        now: Double = Date().timeIntervalSince1970 * 1000,
        makeID: () -> String = { UUID().uuidString.lowercased() }
    ) -> [HistoryItem] {
        guard let array = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            return []
        }
        return array.compactMap { element -> HistoryItem? in
            guard let object = element as? [String: Any] else { return nil }

            let isLegacy = object["isPinned"] != nil
            var createdAt = (object["createdAt"] as? NSNumber)?.doubleValue ?? 0
            if isLegacy, createdAt != 0 {
                createdAt = (createdAt + Date.timeIntervalBetween1970AndReferenceDate) * 1000
            }
            if !createdAt.isFinite || createdAt == 0 {
                createdAt = now
            }

            var item = HistoryItem(
                id: (object["id"] as? String) ?? makeID(),
                pinned: ((object["pinned"] ?? object["isPinned"]) as? Bool) ?? false,
                createdAt: createdAt
            )
            if let nickname = object["nickname"] as? String {
                let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    item.nickname = String(trimmed.prefix(HistoryLimits.maxNicknameCharacters))
                }
            }
            if let deletedAt = (object["deletedAt"] as? NSNumber)?.doubleValue,
               deletedAt.isFinite, deletedAt > 0 {
                item.deletedAt = deletedAt
            }

            if (object["type"] as? String) == "image" {
                guard let fileName = object["fileName"] as? String,
                      !fileName.isEmpty,
                      (fileName as NSString).lastPathComponent == fileName,
                      fileName != "..",
                      let mimeType = object["mimeType"] as? String,
                      HistoryLimits.imageMimeTypes[mimeType] != nil,
                      let checksum = object["checksum"] as? String,
                      imageExists(fileName) else {
                    return nil
                }
                item.kind = .image
                item.fileName = fileName
                item.mimeType = mimeType
                item.checksum = checksum
                item.byteSize = max(0, (object["byteSize"] as? NSNumber)?.intValue ?? 0)
                return item
            }

            guard let text = object["text"] as? String else { return nil }
            item.text = String(text.prefix(HistoryLimits.maxItemCharacters))
            return item
        }
    }
}
