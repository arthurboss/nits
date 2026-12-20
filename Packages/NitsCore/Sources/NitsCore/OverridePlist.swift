import Foundation

public enum OverridePlistError: Error, Equatable, Sendable, LocalizedError {
    case invalidPlistRoot
    case missingScaleResolutions
    case invalidScaleResolutionType
    case invalidScaleResolutionLength(Int)
    case invalidScaleResolution(index: Int, reason: String)
    case tooManyEntries(Int)
    case invalidMetadata(String)
    case invalidBase64
    case payloadTooLarge(Int)
    case invalidVendorID
    case internalSerializationFailure(String)

    public var errorDescription: String? {
        switch self {
        case .invalidPlistRoot:
            return "The override is not a property list dictionary."
        case .missingScaleResolutions:
            return "The override has no scale-resolutions array."
        case .invalidScaleResolutionType:
            return "scale-resolutions must contain data entries."
        case .invalidScaleResolutionLength(let length):
            return "A scale resolution entry has an unsupported length of \(length) bytes (expected 8, 12, or 16)."
        case .invalidScaleResolution(let index, let reason):
            return "Scale resolution \(index + 1) is invalid: \(reason)."
        case .tooManyEntries(let count):
            return "The override contains \(count) resolutions; at most \(OverridePlistLimits.maximumEntries) are allowed."
        case .invalidMetadata(let message):
            return message
        case .invalidBase64:
            return "The override data is not valid Base64."
        case .payloadTooLarge(let bytes):
            return "The override is \(bytes) bytes; at most \(OverridePlistLimits.maximumBytes) are allowed."
        case .invalidVendorID:
            return "The display vendor ID must not be zero."
        case .internalSerializationFailure(let message):
            return "Could not build the override property list: \(message)"
        }
    }
}

public enum OverridePlistLimits {
    public static let maximumEntries = 512
    public static let maximumDimension = 65_535
    public static let maximumBytes = 256 * 1024
    public static let maximumNameLength = 64
}

public enum ScaleResolutionFormat: String, CaseIterable, Codable, Hashable, Sendable {
    /// `[width][height]`, 8 bytes.
    case compact8
    /// `[width][height][flags]`, 12 bytes. The form Apple's own overrides mostly use.
    case standard12
    /// `[width][height][flags][attributes]`, 16 bytes.
    case extended16

    public var byteCount: Int {
        switch self {
        case .compact8: return 8
        case .standard12: return 12
        case .extended16: return 16
        }
    }

    public var displayName: String {
        "\(byteCount)-byte"
    }
}

/// One big-endian backing resolution in `scale-resolutions`.
///
/// Entry layout follows Apple's own override files; encoding approach informed
/// by Crisp (MIT).
public struct ScaleResolution: Hashable, Codable, Sendable {
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var flags: UInt32
    public var attributes: UInt32
    public var format: ScaleResolutionFormat

    public init(
        pixelWidth: Int,
        pixelHeight: Int,
        format: ScaleResolutionFormat = .standard12
    ) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.format = format
        switch format {
        case .compact8:
            flags = 0
            attributes = 0
        case .standard12:
            flags = 1
            attributes = 0
        case .extended16:
            // Matches the valid / validForHiRes / validForMirroring flags Apple
            // uses for HiDPI entries in its own overrides.
            flags = 9
            attributes = 0x00A0_0000
        }
    }

    public init(
        pixelWidth: Int,
        pixelHeight: Int,
        flags: UInt32,
        attributes: UInt32,
        format: ScaleResolutionFormat
    ) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.flags = flags
        self.attributes = attributes
        self.format = format
    }

    public func validated(index: Int = 0) throws {
        guard (1...OverridePlistLimits.maximumDimension).contains(pixelWidth),
              (1...OverridePlistLimits.maximumDimension).contains(pixelHeight)
        else {
            throw OverridePlistError.invalidScaleResolution(
                index: index,
                reason: "pixel dimensions must be between 1 and \(OverridePlistLimits.maximumDimension)"
            )
        }
    }

    /// Big-endian bytes for the property list's data value.
    public func encoded() throws -> Data {
        try validated()
        var data = Data(capacity: format.byteCount)
        appendBigEndian(UInt32(pixelWidth), to: &data)
        appendBigEndian(UInt32(pixelHeight), to: &data)
        if format != .compact8 {
            appendBigEndian(flags, to: &data)
        }
        if format == .extended16 {
            appendBigEndian(attributes, to: &data)
        }
        return data
    }

    public static func decode(_ data: Data, index: Int = 0) throws -> ScaleResolution {
        guard let format = ScaleResolutionFormat(byteCount: data.count) else {
            throw OverridePlistError.invalidScaleResolutionLength(data.count)
        }
        let words = data.withUnsafeBytes { raw -> [UInt32] in
            guard let base = raw.baseAddress else { return [] }
            return (0..<(data.count / 4)).map {
                UInt32(bigEndian: base.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))
            }
        }
        let resolution = ScaleResolution(
            pixelWidth: Int(words[0]),
            pixelHeight: Int(words[1]),
            flags: words.count > 2 ? words[2] : 0,
            attributes: words.count > 3 ? words[3] : 0,
            format: format
        )
        try resolution.validated(index: index)
        return resolution
    }

    private func appendBigEndian(_ value: UInt32, to data: inout Data) {
        let bigEndian = value.bigEndian
        withUnsafeBytes(of: bigEndian) { data.append(contentsOf: $0) }
    }
}

private extension ScaleResolutionFormat {
    init?(byteCount: Int) {
        switch byteCount {
        case 8: self = .compact8
        case 12: self = .standard12
        case 16: self = .extended16
        default: return nil
        }
    }
}

/// A validated model of a display override property list.
public struct OverridePlist: Hashable, Sendable {
    public static let nitsMarkerKey = "NitsManaged"
    public static let defaultIOGFlags: UInt32 = 4

    public var vendorID: UInt32?
    public var productID: UInt32?
    public var productName: String?
    public var ioGFlags: UInt32?
    public var scaleResolutions: [ScaleResolution]
    public var managedByNits: Bool

    public init(
        vendorID: UInt32? = nil,
        productID: UInt32? = nil,
        productName: String? = nil,
        ioGFlags: UInt32? = nil,
        scaleResolutions: [ScaleResolution],
        managedByNits: Bool = true
    ) {
        self.vendorID = vendorID
        self.productID = productID
        self.productName = productName
        self.ioGFlags = ioGFlags
        self.scaleResolutions = scaleResolutions
        self.managedByNits = managedByNits
    }

    public func validated() throws {
        if let vendorID {
            try OverrideLocation.validate(vendor: vendorID)
        }
        if let productName {
            try Self.validateProductName(productName)
        }
        guard !scaleResolutions.isEmpty else {
            throw OverridePlistError.missingScaleResolutions
        }
        guard scaleResolutions.count <= OverridePlistLimits.maximumEntries else {
            throw OverridePlistError.tooManyEntries(scaleResolutions.count)
        }
        for (index, resolution) in scaleResolutions.enumerated() {
            try resolution.validated(index: index)
        }
    }

    /// Builds XML property-list bytes. When `existing` is provided, unrelated
    /// keys from that document are preserved and only the keys Nits owns are
    /// replaced.
    public func encoded(mergingInto existing: Data? = nil) throws -> Data {
        try validated()
        var dictionary = try Self.rootDictionary(from: existing)
        if let vendorID {
            dictionary["DisplayVendorID"] = Int(vendorID)
        }
        if let productID {
            dictionary["DisplayProductID"] = Int(productID)
        }
        if let productName, !productName.isEmpty {
            dictionary["DisplayProductName"] = productName
        }
        dictionary["IOGFlags"] = Int(ioGFlags ?? Self.defaultIOGFlags)
        dictionary["scale-resolutions"] = try scaleResolutions.map { try $0.encoded() }
        dictionary[Self.nitsMarkerKey] = true

        let data: Data
        do {
            data = try PropertyListSerialization.data(
                fromPropertyList: dictionary,
                format: .xml,
                options: 0
            )
        } catch {
            throw OverridePlistError.internalSerializationFailure(error.localizedDescription)
        }
        guard data.count <= OverridePlistLimits.maximumBytes else {
            throw OverridePlistError.payloadTooLarge(data.count)
        }
        return data
    }

    public static func parse(_ data: Data) throws -> OverridePlist {
        guard data.count <= OverridePlistLimits.maximumBytes else {
            throw OverridePlistError.payloadTooLarge(data.count)
        }
        let dictionary = try rootDictionary(from: data)
        guard let rawResolutions = dictionary["scale-resolutions"] else {
            throw OverridePlistError.missingScaleResolutions
        }
        guard let entries = rawResolutions as? [Data] else {
            throw OverridePlistError.invalidScaleResolutionType
        }
        guard entries.count <= OverridePlistLimits.maximumEntries else {
            throw OverridePlistError.tooManyEntries(entries.count)
        }
        let resolutions = try entries.enumerated().map { index, entry in
            try ScaleResolution.decode(entry, index: index)
        }
        let productName = (dictionary["DisplayProductName"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let productName, !productName.isEmpty {
            try validateProductName(productName)
        }
        return OverridePlist(
            vendorID: number(dictionary["DisplayVendorID"]),
            productID: number(dictionary["DisplayProductID"]),
            productName: productName?.isEmpty == true ? nil : productName,
            ioGFlags: number(dictionary["IOGFlags"]),
            scaleResolutions: resolutions,
            managedByNits: marker(in: dictionary)
        )
    }

    public static func validate(_ data: Data) throws {
        _ = try parse(data)
    }

    public static func containsNitsMarker(_ data: Data) -> Bool {
        guard let dictionary = try? rootDictionary(from: data) else { return false }
        return marker(in: dictionary)
    }

    public static func base64(_ data: Data) -> String {
        data.base64EncodedString()
    }

    public static func data(base64: String) throws -> Data {
        let alphabet = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=")
        guard !base64.isEmpty, base64.allSatisfy({ alphabet.contains($0) }) else {
            throw OverridePlistError.invalidBase64
        }
        guard let data = Data(base64Encoded: base64) else {
            throw OverridePlistError.invalidBase64
        }
        return data
    }

    private static func rootDictionary(from data: Data?) throws -> [String: Any] {
        guard let data else { return [:] }
        let value: Any
        do {
            value = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        } catch {
            throw OverridePlistError.invalidPlistRoot
        }
        guard let dictionary = value as? [String: Any] else {
            throw OverridePlistError.invalidPlistRoot
        }
        return dictionary
    }

    private static func number(_ value: Any?) -> UInt32? {
        guard let number = value as? NSNumber else { return nil }
        let raw = number.uint64Value
        guard raw <= UInt64(UInt32.max) else { return nil }
        return UInt32(raw)
    }

    private static func marker(in dictionary: [String: Any]) -> Bool {
        (dictionary[nitsMarkerKey] as? NSNumber)?.boolValue == true
    }

    private static func validateProductName(_ name: String) throws {
        guard !name.isEmpty,
              name.count <= OverridePlistLimits.maximumNameLength,
              !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else {
            throw OverridePlistError.invalidMetadata("The display name must be 1-\(OverridePlistLimits.maximumNameLength) printable characters.")
        }
    }
}
