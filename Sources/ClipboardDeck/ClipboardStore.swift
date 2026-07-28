import Combine
import Foundation

@MainActor
final class ClipboardStore: ObservableObject {
    @Published private(set) var items: [HistoryItem] = []
    @Published var query = ""
    @Published var isPaused = false

    private let historyURL: URL
    private let persistenceQueue = DispatchQueue(
        label: "io.github.prateekkumaroriginal.clipboard-deck.persistence",
        qos: .utility
    )
    private var pendingSave: DispatchWorkItem?

    init(fileManager: FileManager = .default) {
        let applicationSupport = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!
        let directory = applicationSupport.appendingPathComponent(
            "Clipboard Deck",
            isDirectory: true
        )
        historyURL = directory.appendingPathComponent("history.json")
        load(fileManager: fileManager, directory: directory)
    }

    var visibleItems: [HistoryItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return HistoryPolicy.prune(items)
        }
        return HistoryPolicy.prune(items).filter {
            $0.text.localizedCaseInsensitiveContains(trimmed)
        }
    }

    func add(_ text: String) {
        guard !isPaused else { return }
        let updated = HistoryPolicy.adding(text, to: items)
        guard updated != items else { return }
        items = updated
        scheduleSave()
    }

    func promote(_ item: HistoryItem) {
        let updated = HistoryPolicy.adding(item.text, to: items)
        guard updated != items else { return }
        items = updated
        scheduleSave()
    }

    func togglePin(_ id: HistoryItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isPinned.toggle()
        items = HistoryPolicy.prune(items)
        scheduleSave()
    }

    func remove(_ id: HistoryItem.ID) {
        items.removeAll { $0.id == id }
        scheduleSave()
    }

    func removeAll() {
        guard !items.isEmpty else { return }
        items = []
        scheduleSave()
    }

    func flush() {
        pendingSave?.cancel()
        let snapshot = items
        let url = historyURL
        persistenceQueue.sync {
            Self.persist(snapshot, to: url)
        }
    }

    private func load(fileManager: FileManager, directory: URL) {
        do {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try fileManager.setAttributes(
                [.posixPermissions: 0o700],
                ofItemAtPath: directory.path
            )
            guard fileManager.fileExists(atPath: historyURL.path) else { return }
            let data = try Data(contentsOf: historyURL)
            items = HistoryPolicy.prune(try JSONDecoder().decode(
                [HistoryItem].self,
                from: data
            ))
        } catch {
            NSLog("Clipboard Deck could not load local history: \(error)")
            items = []
        }
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let snapshot = items
        let url = historyURL
        let work = DispatchWorkItem {
            Self.persist(snapshot, to: url)
        }
        pendingSave = work
        persistenceQueue.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    nonisolated private static func persist(
        _ items: [HistoryItem],
        to url: URL
    ) {
        do {
            let data = try JSONEncoder().encode(items)
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path
            )
        } catch {
            NSLog("Clipboard Deck could not save local history: \(error)")
        }
    }
}
