import AppKit
import ClipboardDeckCore
import ImageIO

/// Adds new screenshots to the history and puts them on the clipboard.
///
/// macOS saves ⌘⇧3 and ⌘⇧4 screenshots as files instead of copying them,
/// so the pasteboard monitor never sees them. The screenshot folder is watched
/// directly because Spotlight can take seconds to index a file; Spotlight only
/// catches screenshots saved somewhere else.
@MainActor
final class ScreenshotWatcher {
    private let library: ClipboardLibrary
    private let monitor: ClipboardMonitor
    private let query = NSMetadataQuery()
    private var observers: [NSObjectProtocol] = []
    private var folder: URL?
    private var folderSource: DispatchSourceFileSystemObject?
    private var knownNames = Set<String>()

    /// Screenshots taken before launch are not imported.
    private let startedAt = Date()
    /// Creation dates of handled screenshots. Unlike paths, these survive
    /// renaming, moving, and editing, which must not copy a screenshot again.
    private var handled = Set<Date>()

    private static let attempts = 20
    private static let retryDelay = 0.1

    init(library: ClipboardLibrary, monitor: ClipboardMonitor) {
        self.library = library
        self.monitor = monitor
    }

    /// Where macOS saves screenshots (Desktop unless changed in Screenshot options).
    static var screenshotFolder: URL {
        if let location = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"),
           !location.isEmpty {
            return URL(fileURLWithPath: (location as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    func start() {
        // Protected folders such as Desktop need access first. Listing the
        // folder shows the macOS prompt once; the call waits for the answer.
        let folder = Self.screenshotFolder
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                _ = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            } catch {
                NSLog("Clipboard Deck: no access to screenshot folder: %@", error.localizedDescription)
            }
            DispatchQueue.main.async { [weak self] in
                self?.watch(folder)
                self?.startQuery()
            }
        }
    }

    func stop() {
        query.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        folderSource?.cancel()
        folderSource = nil
    }

    // MARK: Screenshot folder

    private func watch(_ folder: URL) {
        folderSource?.cancel()
        folderSource = nil
        self.folder = folder
        knownNames = []

        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else {
            NSLog("Clipboard Deck: could not watch screenshot folder")
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: .write, queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.scanFolder() }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        folderSource = source
        scanFolder()
    }

    private func scanFolder() {
        guard let folder,
              let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        let current = Set(names)
        let fresh = current.subtracting(knownNames)
        knownNames = current
        // macOS writes to a hidden file first, then renames it.
        for name in fresh where !name.hasPrefix(".") {
            consider(folder.appendingPathComponent(name), attemptsLeft: Self.attempts)
        }
    }

    // MARK: Spotlight

    private func startQuery() {
        query.predicate = NSPredicate(format: "kMDItemIsScreenCapture == 1")
        query.searchScopes = [NSMetadataQueryLocalComputerScope]
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSMetadataQueryDidUpdate, object: query, queue: .main
        ) { [weak self] notification in
            let added = notification.userInfo?[NSMetadataQueryUpdateAddedItemsKey] as? [NSMetadataItem] ?? []
            let paths = added.compactMap { $0.value(forAttribute: NSMetadataItemPathKey) as? String }
            MainActor.assumeIsolated { self?.spotlightAdded(paths) }
        })
        query.start()
    }

    private func spotlightAdded(_ paths: [String]) {
        for path in paths {
            consider(URL(fileURLWithPath: path), attemptsLeft: Self.attempts)
        }
        // The save location may have been changed in Screenshot options.
        let current = Self.screenshotFolder
        if folder != current {
            watch(current)
        }
    }

    // MARK: Capture

    /// Adds the file if it is a new screenshot. The screen capture mark and
    /// the image data can arrive shortly after the file appears, so retry.
    private func consider(_ url: URL, attemptsLeft: Int) {
        guard let mimeType = Self.mimeTypes[url.pathExtension.lowercased()],
              let capturedAt = try? FileManager.default
                  .attributesOfItem(atPath: url.path)[.creationDate] as? Date,
              capturedAt >= startedAt,
              !handled.contains(capturedAt) else { return }

        guard Self.isScreenCapture(url),
              let data = try? Data(contentsOf: url),
              Self.isComplete(data) else {
            if attemptsLeft > 1 {
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelay) { [weak self] in
                    self?.consider(url, attemptsLeft: attemptsLeft - 1)
                }
            }
            return
        }
        handled.insert(capturedAt)
        guard !library.isPaused, !monitor.isScreenLocked else { return }

        if let mimeType {
            add(data, mimeType: mimeType, capturedAt: capturedAt)
        } else if data.count <= HistoryLimits.maxImageBytes * 4,
                  let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) {
            add(png, mimeType: "image/png", capturedAt: capturedAt)
        }
    }

    private func add(_ data: Data, mimeType: String, capturedAt: Date) {
        monitor.copyScreenshot(data, mimeType: mimeType, capturedAt: capturedAt)
        library.addImage(data, mimeType: mimeType, capturedAt: capturedAt)
    }

    /// Screenshot formats. Those mapped to nil are stored as PNG. Screen
    /// recordings and PDFs are not images.
    private static let mimeTypes: [String: String?] = [
        "png": "image/png",
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "gif": "image/gif",
        "bmp": "image/bmp",
        "tif": nil,
        "tiff": nil,
        "heic": nil,
        "heif": nil,
    ]

    private static func isScreenCapture(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0
    }

    private static func isComplete(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetStatus(source) == .statusComplete && CGImageSourceGetCount(source) > 0
    }
}
