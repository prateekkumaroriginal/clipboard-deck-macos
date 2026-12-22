import Foundation

/// Filters history for the search field.
///
/// A query that starts with `#` searches without the marker and puts
/// nickname matches before content matches. Existing order is kept within
/// each group.
public func filterItems(_ items: [HistoryItem], query rawQuery: String) -> [HistoryItem] {
    let query = rawQuery
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased()
    guard !query.isEmpty else { return items }

    let isTagSearch = query.hasPrefix("#")
    let needle = isTagSearch
        ? String(query.dropFirst().drop(while: { $0.isWhitespace }))
        : query

    func includes(_ haystack: String) -> Bool {
        needle.isEmpty || haystack.lowercased().contains(needle)
    }
    func nicknameMatches(_ item: HistoryItem) -> Bool {
        guard let nickname = item.nickname else { return false }
        return includes(nickname)
    }
    func contentMatches(_ item: HistoryItem) -> Bool {
        includes(item.kind == .text ? item.text : "screenshot image")
    }

    guard isTagSearch else {
        return items.filter { nicknameMatches($0) || contentMatches($0) }
    }

    var tagged: [HistoryItem] = []
    var other: [HistoryItem] = []
    for item in items {
        if nicknameMatches(item) {
            tagged.append(item)
        } else if contentMatches(item) {
            other.append(item)
        }
    }
    return tagged + other
}
