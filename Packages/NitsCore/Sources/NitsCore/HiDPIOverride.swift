import Foundation

public struct LogicalResolution: Hashable, Codable, Sendable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    public var label: String { "\(width) × \(height)" }

    public var backingWidth: Int { width * 2 }
    public var backingHeight: Int { height * 2 }
}

public enum HiDPIOverride {
    public static let minimumLogicalWidth = 800
    public static let minimumLogicalHeight = 600

    /// The coarse HiDPI ladder macOS usually exposes: native plus 75%, 62.5%,
    /// and 50%, holding the panel aspect ratio and skipping tiny sizes.
    public static func standardLogicalSizes(
        nativeWidth: Int,
        nativeHeight: Int
    ) -> [LogicalResolution] {
        guard nativeWidth > 0, nativeHeight > 0 else { return [] }
        var sizes: [LogicalResolution] = []
        var seen = Set<LogicalResolution>()
        for (index, scale) in [1.0, 0.75, 0.625, 0.5].enumerated() {
            let width = even(Int((Double(nativeWidth) * scale).rounded()))
            let height = even(Int((Double(nativeHeight) * scale).rounded()))
            guard width > 0, height > 0 else { continue }
            // The native size is always offered; only smaller steps are filtered.
            guard index == 0 || (width >= minimumLogicalWidth && height >= minimumLogicalHeight) else {
                continue
            }
            let size = LogicalResolution(width: width, height: height)
            if seen.insert(size).inserted {
                sizes.append(size)
            }
        }
        return sizes
    }

    /// The largest logical size whose backing reaches the panel's full pixel
    /// resolution. Overrides store 2x backing sizes, so a 4K panel yields
    /// 1920 × 1080 (from its HiDPI mode) and a 1080p panel yields 960 × 540.
    public static func nativeLogicalSize(from modes: [ModeDescriptor]) -> LogicalResolution? {
        let maxArea = modes.map { $0.pixelWidth * $0.pixelHeight }.max() ?? 0
        guard maxArea > 0 else { return nil }
        let largest = modes.filter { $0.pixelWidth * $0.pixelHeight == maxArea }
        if let hidpi = largest.first(where: { $0.isHiDPI }) {
            return LogicalResolution(width: hidpi.width, height: hidpi.height)
        }
        guard let oneX = largest.first(where: { !$0.isHiDPI }) else { return nil }
        let width = (oneX.width / 2) & ~1
        let height = (oneX.height / 2) & ~1
        guard width > 0, height > 0 else { return nil }
        return LogicalResolution(width: width, height: height)
    }

    public static func entries(
        for logicalSizes: [LogicalResolution],
        format: ScaleResolutionFormat = .standard12
    ) throws -> [ScaleResolution] {
        guard !logicalSizes.isEmpty else {
            throw OverridePlistError.missingScaleResolutions
        }
        guard logicalSizes.count <= OverridePlistLimits.maximumEntries else {
            throw OverridePlistError.tooManyEntries(logicalSizes.count)
        }
        return try logicalSizes.enumerated().map { index, size in
            guard size.width > 0, size.height > 0 else {
                throw OverridePlistError.invalidScaleResolution(
                    index: index,
                    reason: "logical dimensions must be positive"
                )
            }
            let resolution = ScaleResolution(
                pixelWidth: size.backingWidth,
                pixelHeight: size.backingHeight,
                format: format
            )
            try resolution.validated(index: index)
            return resolution
        }
    }

    private static func even(_ value: Int) -> Int {
        value & ~1
    }
}

/// Everything needed to write one persistent HiDPI override.
public struct HiDPIOverridePlan: Hashable, Sendable {
    public var vendor: UInt32
    public var product: UInt32
    public var productName: String?
    public var logicalSizes: [LogicalResolution]
    public var format: ScaleResolutionFormat

    public init(
        vendor: UInt32,
        product: UInt32,
        productName: String? = nil,
        logicalSizes: [LogicalResolution],
        format: ScaleResolutionFormat = .standard12
    ) {
        self.vendor = vendor
        self.product = product
        self.productName = productName
        self.logicalSizes = logicalSizes
        self.format = format
    }

    public static func standard(
        vendor: UInt32,
        product: UInt32,
        productName: String?,
        nativeWidth: Int,
        nativeHeight: Int,
        format: ScaleResolutionFormat = .standard12
    ) -> HiDPIOverridePlan {
        HiDPIOverridePlan(
            vendor: vendor,
            product: product,
            productName: productName,
            logicalSizes: HiDPIOverride.standardLogicalSizes(
                nativeWidth: nativeWidth,
                nativeHeight: nativeHeight
            ),
            format: format
        )
    }

    public func scaleResolutions() throws -> [ScaleResolution] {
        try HiDPIOverride.entries(for: logicalSizes, format: format)
    }

    public func plistData() throws -> Data {
        let plist = OverridePlist(
            vendorID: vendor,
            productID: product,
            productName: productName,
            ioGFlags: OverridePlist.defaultIOGFlags,
            scaleResolutions: try scaleResolutions()
        )
        return try plist.encoded()
    }
}
