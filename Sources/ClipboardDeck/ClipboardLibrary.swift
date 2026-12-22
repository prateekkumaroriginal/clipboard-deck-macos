import AppKit
import ClipboardDeckCore
import CryptoKit
import Foundation
import ImageIO

/// Owns the history store, its on-disk JSON, saved screenshots, and the
/// Recycle Bin expiry timer.
@MainActor
final class ClipboardLibrary: ObservableObject {
    let store = HistoryStore()

    /// Incremented after every history change so views can refresh.
    @Published private(set) var revision = 0
    @Published var isPaused = false

    let directory: URL
    let imageDirectory: URL
    private let historyURL: URL
    private let io = DispatchQueue(label: "clipboard-deck.persistence", qos: .utility)
    private var pendingSave: DispatchWorkItem?
    private var purgeTimer: Timer?

    /// Pasteboard change count produced by Clipboard Deck itself, so that
    /// putting an entry back on the clipboard is not captured again.
    var ownChangeCount: Int?

    init(fileManager: FileManager = .default) {
        if let override = ProcessInfo.processInfo.environment["CLIPBOARD_DECK_DATA_DIR"], !override.isEmpty {
            // Development and testing: keep history out of the real location.
            directory = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            directory = support.appendingPathComponent("Clipboard Deck", isDirectory: true)
        }
        imageDirectory = directory.appendingPathComponent("images", isDirectory: true)
        historyURL = directory.appendingPathComponent("history.json")

        store.onChange = { [weak self] in self?.historyChanged() }
        store.onImageUnused = { [weak self] item in self?.deleteImageFile(item) }

        Self.makePrivateDirectory(directory)
        if let data = try? Data(contentsOf: historyURL) {
            let imageDirectory = imageDirectory
            store.items = HistoryStore.deserialize(data, imageExists: { name in
                fileManager.fileExists(atPath: imageDirectory.appendingPathComponent(name).path)
            })
            store.prune()
            store.purgeExpired()
        }
        schedulePurge()
    }

    func imageURL(for item: HistoryItem) -> URL? {
        item.fileName.map { imageDirectory.appendingPathComponent($0) }
    }

    // MARK: Capture

    func addText(_ text: String) {
        guard !isPaused else { return }
        store.add(text)
    }

    /// Saves image bytes under their SHA-256 name, then records the entry.
    func addImage(_ data: Data, mimeType: String, capturedAt: Date = Date()) {
        guard !isPaused,
              let fileExtension = HistoryLimits.imageMimeTypes[mimeType],
              !data.isEmpty,
              data.count <= HistoryLimits.maxImageBytes else { return }

        let checksum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let fileName = "\(checksum).\(fileExtension)"
        let url = imageDirectory.appendingPathComponent(fileName)
        let imageDirectory = imageDirectory
        io.async { [weak self] in
            do {
                Self.makePrivateDirectory(imageDirectory)
                try data.write(to: url, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            } catch {
                NSLog("Clipboard Deck: image save failed: \(error.localizedDescription)")
                return
            }
            DispatchQueue.main.async {
                guard let self, !self.isPaused else { return }
                self.store.addImage(
                    mimeType: mimeType,
                    fileName: fileName,
                    checksum: checksum,
                    byteSize: data.count,
                    createdAt: capturedAt.timeIntervalSince1970 * 1000
                )
            }
        }
    }

    // MARK: Putting entries back on the clipboard

    func copyText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        ownChangeCount = pasteboard.changeCount
    }

    /// Returns false when the saved screenshot file is missing.
    func copyImage(_ item: HistoryItem) -> Bool {
        guard let url = imageURL(for: item),
              let data = try? Data(contentsOf: url) else { return false }
        copyImage(data, mimeType: item.mimeType ?? "image/png")
        return true
    }

    func copyImage(_ data: Data, mimeType: String) {
        let pasteboardItem = NSPasteboardItem()
        let type = ClipboardMonitor.pasteboardType(forMimeType: mimeType)
        pasteboardItem.setData(data, forType: type)
        if type != .tiff, let tiff = NSImage(data: data)?.tiffRepresentation {
            pasteboardItem.setData(tiff, forType: .tiff)
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([pasteboardItem])
        ownChangeCount = pasteboard.changeCount
    }

    // MARK: Persistence

    func flush() {
        pendingSave?.cancel()
        let data = store.serialized()
        let url = historyURL
        let directory = directory
        io.sync { Self.write(data, to: url, directory: directory) }
    }

    private func historyChanged() {
        revision &+= 1
        scheduleSave()
        schedulePurge()
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let data = store.serialized()
        let url = historyURL
        let directory = directory
        let work = DispatchWorkItem { Self.write(data, to: url, directory: directory) }
        pendingSave = work
        io.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    nonisolated private static func write(_ data: Data, to url: URL, directory: URL) {
        do {
            makePrivateDirectory(directory)
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            NSLog("Clipboard Deck: could not save history: \(error.localizedDescription)")
        }
    }

    nonisolated private static func makePrivateDirectory(_ url: URL) {
        let fileManager = FileManager.default
        try? fileManager.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    }

    private func deleteImageFile(_ item: HistoryItem) {
        guard let url = imageURL(for: item) else { return }
        ThumbnailCache.shared.remove(url)
        io.async {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Wakes up at the next Recycle Bin expiry.
    private func schedulePurge() {
        purgeTimer?.invalidate()
        purgeTimer = nil
        guard let nextExpiry = store.nextArchiveExpiry() else { return }

        let delay = max(1, min((nextExpiry - Date().timeIntervalSince1970 * 1000) / 1000, 2_147_483))
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if !self.store.purgeExpired() {
                    self.schedulePurge()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        purgeTimer = timer
    }
}

/// Small, downsampled screenshot previews.
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSURL, NSImage>()

    func image(for url: URL) -> NSImage? {
        if let cached = cache.object(forKey: url as NSURL) {
            return cached
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 224,
              ] as CFDictionary) else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        cache.setObject(image, forKey: url as NSURL)
        return image
    }

    func remove(_ url: URL) {
        cache.removeObject(forKey: url as NSURL)
    }
}
