import AppKit
import SwiftUI

/// Background for a floating Nits window (menu-bar panel, brightness HUD).
///
/// Uses Liquid Glass when the user allows transparency and falls back to an
/// opaque window color when Reduce Transparency is on. Increase Contrast
/// thickens the edge so the surface stays visible over busy wallpaper.
struct FloatingSurface: ViewModifier {
    var cornerRadius: CGFloat

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay { border(shape) }
                .clipShape(shape)
        } else {
            content
                .glassEffect(.regular, in: shape)
                .clipShape(shape)
                .overlay { border(shape) }
        }
    }

    @ViewBuilder
    private func border(_ shape: RoundedRectangle) -> some View {
        if contrast == .increased {
            shape.strokeBorder(Color.primary.opacity(0.35), lineWidth: 1)
        } else {
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.32), Color.primary.opacity(0.06)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.75
            )
        }
    }
}

/// Lightweight card used for elements that sit inside a floating surface.
///
/// Deliberately not glass: stacking glass on glass muddies both layers, and a
/// translucent fill tracks Reduce Transparency and Increase Contrast for free.
struct RowSurface: ViewModifier {
    var cornerRadius: CGFloat

    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(
                shape.fill(
                    LinearGradient(
                        colors: [Color.primary.opacity(0.055), Color.primary.opacity(0.035)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            )
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(Color.primary.opacity(0.28), lineWidth: 1)
                } else {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.primary.opacity(0.12), Color.primary.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
                }
            }
    }
}

extension View {
    func floatingSurface(cornerRadius: CGFloat) -> some View {
        modifier(FloatingSurface(cornerRadius: cornerRadius))
    }

    func rowSurface(cornerRadius: CGFloat) -> some View {
        modifier(RowSurface(cornerRadius: cornerRadius))
    }
}
