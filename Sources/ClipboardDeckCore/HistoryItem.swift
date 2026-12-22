import Foundation

public enum HistoryLimits {
    public static let historyLimit = 200
    public static let maxItemCharacters = 20_000
    public static let maxNicknameCharacters = 80
    public static let maxImageBytes = 25 * 1024 * 1024
    public static let imageCacheLimit = 250 * 1024 * 1024
    public static let archiveRetentionMilliseconds: Double = 7 * 24 * 60 * 60 * 1000
    public static let dayMilliseconds: Double = 24 * 60 * 60 * 1000
    public static let textLengthError = "Text must be 20,000 characters or fewer."

    /// Image MIME types Clipboard Deck saves, mapped to file extensions.
    public static let imageMimeTypes: [String: String] = [
        "image/png": "png",
        "image/jpeg": "jpg",
        "image/webp": "webp",
        "image/gif": "gif",
        "image/bmp": "bmp",
    ]
}

public enum HistoryItemKind: String, Equatable {
    case text
    case image
}

public struct HistoryItem: Identifiable, Equatable {
    public var id: String
    public var kind: HistoryItemKind
    /// Clipboard text. Empty for images.
    public var text: String
    public var pinned: Bool
    /// Milliseconds since 1970, matching the GNOME history format.
    public var createdAt: Double
    public var nickname: String?
    /// Set while the item is in the Recycle Bin.
    public var deletedAt: Double?
    public var mimeType: String?
    public var fileName: String?
    public var checksum: String?
    public var byteSize: Int

    public init(
        id: String,
        kind: HistoryItemKind = .text,
        text: String = "",
        pinned: Bool = false,
        createdAt: Double = 0,
        nickname: String? = nil,
        deletedAt: Double? = nil,
        mimeType: String? = nil,
        fileName: String? = nil,
        checksum: String? = nil,
        byteSize: Int = 0
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.pinned = pinned
        self.createdAt = createdAt
        self.nickname = nickname
        self.deletedAt = deletedAt
        self.mimeType = mimeType
        self.fileName = fileName
        self.checksum = checksum
        self.byteSize = byteSize
    }

    public var isArchived: Bool {
        guard let deletedAt else { return false }
        return deletedAt.isFinite && deletedAt > 0
    }
}

/// Collapses whitespace and shortens long text for one-line previews.
public func compactPreview(_ text: String) -> String {
    let compact = text
        .split(whereSeparator: { $0.isWhitespace })
        .joined(separator: " ")
    return compact.count > 180 ? "\(compact.prefix(179))…" : compact
}

/// "Archived 2 days ago · Deletes in 5 days"
public func archiveExpiryLabel(deletedAt: Double, now: Double) -> String {
    let day = HistoryLimits.dayMilliseconds
    let archivedDays = Int(((now - deletedAt) / day).rounded(.down))
    let remainingDays = max(0, Int(
        ((deletedAt + HistoryLimits.archiveRetentionMilliseconds - now) / day)
            .rounded(.up)
    ))
    let archivedText = archivedDays == 0
        ? "Archived today"
        : "Archived \(archivedDays) day\(archivedDays == 1 ? "" : "s") ago"
    let expiryText = remainingDays == 0
        ? "Deletes today"
        : "Deletes in \(remainingDays) day\(remainingDays == 1 ? "" : "s")"
    return "\(archivedText) · \(expiryText)"
}
