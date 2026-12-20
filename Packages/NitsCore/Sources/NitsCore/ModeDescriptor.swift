import Foundation

public struct ModeDescriptor: Codable, Hashable, Sendable {
    public var ioDisplayModeID: Int32
    public var width: Int
    public var height: Int
    public var pixelWidth: Int
    public var pixelHeight: Int
    /// Refresh rate in hertz; 0 means the display does not report one.
    public var refreshRate: Double

    public init(
        ioDisplayModeID: Int32,
        width: Int,
        height: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        refreshRate: Double
    ) {
        self.ioDisplayModeID = ioDisplayModeID
        self.width = width
        self.height = height
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
    }

    public var isHiDPI: Bool {
        pixelWidth > width
    }

    public var resolutionLabel: String {
        "\(width) × \(height)\(isHiDPI ? " HiDPI" : "")"
    }

    public var refreshLabel: String? {
        guard refreshRate > 0 else { return nil }
        let rounded = refreshRate.rounded()
        if abs(refreshRate - rounded) < 0.01 {
            return "\(Int(rounded)) Hz"
        }
        return String(format: "%.2f Hz", refreshRate)
    }

    public var stableID: String {
        "\(ioDisplayModeID)-\(width)x\(height)-\(pixelWidth)x\(pixelHeight)-\(refreshRate)"
    }
}
