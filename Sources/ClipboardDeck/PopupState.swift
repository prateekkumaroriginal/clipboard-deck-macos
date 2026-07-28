import Combine
import Foundation

@MainActor
final class PopupState: ObservableObject {
    @Published var selectedID: HistoryItem.ID?

    func synchronize(with items: [HistoryItem]) {
        guard !items.isEmpty else {
            selectedID = nil
            return
        }
        if let selectedID, items.contains(where: { $0.id == selectedID }) {
            return
        }
        selectedID = items[0].id
    }

    func move(by delta: Int, through items: [HistoryItem]) {
        guard !items.isEmpty else {
            selectedID = nil
            return
        }
        let current = selectedID.flatMap { selected in
            items.firstIndex { $0.id == selected }
        } ?? 0
        let next = (current + delta + items.count) % items.count
        selectedID = items[next].id
    }

    func selectedItem(in items: [HistoryItem]) -> HistoryItem? {
        guard let selectedID else { return items.first }
        return items.first { $0.id == selectedID } ?? items.first
    }
}
