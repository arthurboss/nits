import CoreGraphics

/// Geometry for overlaying an update badge dot on a menu bar icon.
///
/// The canvas keeps the symbol's size, so adding the dot does not shift the
/// icon inside the status item. The dot sits fully inside the canvas at the
/// top-right corner, so it is never clipped by the image bounds.
public struct UpdateBadgeLayout: Equatable, Sendable {
    public static let defaultDotInset: CGFloat = 0.5
    public static let defaultDotDiameterFraction: CGFloat = 0.3
    public static let minimumDotDiameter: CGFloat = 4
    public static let defaultDotGapFraction: CGFloat = 0.2

    public let symbolSize: CGSize
    public let canvasSize: CGSize
    public let symbolOrigin: CGPoint
    public let dotRect: CGRect
    public let dotGap: CGFloat

    public init(
        symbolSize: CGSize,
        dotDiameter: CGFloat? = nil,
        dotInset: CGFloat = defaultDotInset,
        dotGapFraction: CGFloat = defaultDotGapFraction
    ) {
        let width = max(0, symbolSize.width)
        let height = max(0, symbolSize.height)
        let inset = max(0, dotInset)

        let proposedDiameter = max(0, dotDiameter ?? max(Self.minimumDotDiameter, height * Self.defaultDotDiameterFraction))
        let availableDiameter = max(0, min(width, height) - 2 * inset)
        let diameter = min(proposedDiameter, availableDiameter)

        self.symbolSize = CGSize(width: width, height: height)
        self.canvasSize = self.symbolSize
        self.symbolOrigin = .zero
        self.dotRect = CGRect(
            x: width - inset - diameter,
            y: height - inset - diameter,
            width: diameter,
            height: diameter
        )
        self.dotGap = diameter > 0 ? max(0.5, diameter * max(0, dotGapFraction)) : 0
    }
}
