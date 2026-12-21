import AppKit
import NitsCore

/// Builds the status item image, optionally overlaying an update-available dot.
///
/// Both variants are template images so the menu bar tints them for the
/// current appearance.
@MainActor
enum StatusItemIcon {
    static let symbolName = "display"

    static func image(updateAvailable: Bool) -> NSImage? {
        // Without an explicit symbol configuration the status bar gets an
        // NSSymbolImageRep that it fails to rasterize, leaving a blank but
        // reserved slot that cannot be clicked.
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        guard let symbol = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: accessibilityDescription(updateAvailable: false)
        )?.withSymbolConfiguration(configuration) else {
            return nil
        }

        guard updateAvailable else {
            symbol.isTemplate = true
            return symbol
        }

        let layout = UpdateBadgeLayout(symbolSize: symbol.size)
        let image = NSImage(size: layout.canvasSize, flipped: false) { _ in
            symbol.draw(in: NSRect(origin: layout.symbolOrigin, size: layout.symbolSize))
            drawBadgeDot(in: layout)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription(updateAvailable: true)
        return image
    }

    static func accessibilityDescription(updateAvailable: Bool) -> String {
        updateAvailable ? "Nits, update available" : "Nits"
    }

    private static func drawBadgeDot(in layout: UpdateBadgeLayout) {
        guard layout.dotRect.width > 0 else { return }

        // Punch a transparent gap first so the dot stays legible where it
        // overlaps the symbol. Template images use only the alpha channel, so
        // the fill color itself is irrelevant.
        let context = NSGraphicsContext.current
        if layout.dotGap > 0 {
            context?.compositingOperation = .destinationOut
            NSColor.black.setFill()
            NSBezierPath(ovalIn: layout.dotRect.insetBy(dx: -layout.dotGap, dy: -layout.dotGap)).fill()
        }

        context?.compositingOperation = .sourceOver
        NSColor.black.setFill()
        NSBezierPath(ovalIn: layout.dotRect).fill()
    }
}
