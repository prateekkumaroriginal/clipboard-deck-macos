import Foundation

struct HistoryItem: Codable, Identifiable, Equatable {
    let id: UUID
    var text: String
    var isPinned: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        text: String,
        isPinned: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.text = text
        self.isPinned = isPinned
        self.createdAt = createdAt
    }
}

enum HistoryPolicy {
    static let limit = 200
    static let maximumCharacters = 20_000

    static func adding(
        _ text: String,
        to items: [HistoryItem],
        now: Date = Date()
    ) -> [HistoryItem] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.count <= maximumCharacters else {
            return items
        }

        var updated = items
        let existing = updated.firstIndex { $0.text == text }
            .map { updated.remove(at: $0) }
        var item = existing ?? HistoryItem(text: text)
        item.createdAt = now
        updated.append(item)
        return prune(updated)
    }

    static func prune(_ items: [HistoryItem]) -> [HistoryItem] {
        let pinned = items
            .filter(\.isPinned)
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(limit)
        let recentLimit = limit - pinned.count
        let recent = items
            .filter { !$0.isPinned }
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(recentLimit)
        return Array(pinned) + Array(recent)
    }
}
