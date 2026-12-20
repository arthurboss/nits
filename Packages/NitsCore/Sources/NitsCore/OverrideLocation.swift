import Foundation

/// Paths and naming rules for the macOS display override store.
///
/// Layout:
/// `/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-<hex>/DisplayProductID-<hex>`
public enum OverrideLocation {
    public static let baseDirectory = "/Library/Displays/Contents/Resources/Overrides"
    public static let vendorPrefix = "DisplayVendorID-"
    public static let productPrefix = "DisplayProductID-"

    public static func vendorDirectoryName(_ vendor: UInt32) -> String {
        "\(vendorPrefix)\(String(vendor, radix: 16))"
    }

    public static func productFileName(_ product: UInt32) -> String {
        "\(productPrefix)\(String(product, radix: 16))"
    }

    public static func directoryPath(vendor: UInt32) -> String {
        "\(baseDirectory)/\(vendorDirectoryName(vendor))"
    }

    public static func filePath(vendor: UInt32, product: UInt32) -> String {
        "\(directoryPath(vendor: vendor))/\(productFileName(product))"
    }

    /// Strict numeric parsing for the hex suffix of `DisplayVendorID-<hex>`.
    public static func parseVendorDirectoryName(_ name: String) -> UInt32? {
        parseHexSuffix(name, prefix: vendorPrefix)
    }

    /// Strict numeric parsing for the hex suffix of `DisplayProductID-<hex>`.
    public static func parseProductFileName(_ name: String) -> UInt32? {
        parseHexSuffix(name, prefix: productPrefix)
    }

    /// Vendor `0` is reserved; the override directory is never valid for it.
    public static func validate(vendor: UInt32) throws {
        guard vendor != 0 else { throw OverridePlistError.invalidVendorID }
    }

    private static func parseHexSuffix(_ value: String, prefix: String) -> UInt32? {
        guard value.hasPrefix(prefix) else { return nil }
        let hex = value.dropFirst(prefix.count)
        guard !hex.isEmpty, hex.allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(hex, radix: 16)
    }
}
