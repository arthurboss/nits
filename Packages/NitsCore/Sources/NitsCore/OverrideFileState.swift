import Foundation

/// A snapshot of an override file on disk, recorded before Nits changes anything.
public struct OverrideFileState: Codable, Hashable, Sendable {
    public enum Ownership: String, Codable, Hashable, Sendable {
        /// No file exists at the override path.
        case absent
        /// The file carries Nits' marker and may be replaced or removed.
        case managedByNits
        /// The file exists but was not written by Nits. Never overwrite or delete it.
        case foreign
    }

    public var path: String
    public var ownership: Ownership
    public var byteCount: Int
    public var modificationDate: Date?
    public var productName: String?
    public var scaleResolutionCount: Int

    public init(
        path: String,
        ownership: Ownership,
        byteCount: Int = 0,
        modificationDate: Date? = nil,
        productName: String? = nil,
        scaleResolutionCount: Int = 0
    ) {
        self.path = path
        self.ownership = ownership
        self.byteCount = byteCount
        self.modificationDate = modificationDate
        self.productName = productName
        self.scaleResolutionCount = scaleResolutionCount
    }

    public var exists: Bool { ownership != .absent }
}
