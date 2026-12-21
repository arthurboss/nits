import SwiftUI

/// Small capsule label for state such as "Main" or "Built-in".
struct BadgeView: View {
    enum Style {
        case neutral
        case accent
    }

    let text: LocalizedStringKey
    var style: Style = .neutral

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(background, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(border, lineWidth: 0.5)
            }
            .fixedSize()
    }

    private var foreground: Color {
        switch style {
        case .neutral: return .secondary
        case .accent: return .accentColor
        }
    }

    private var background: Color {
        switch style {
        case .neutral: return Color.primary.opacity(0.07)
        case .accent: return Color.accentColor.opacity(0.14)
        }
    }

    private var border: Color {
        switch style {
        case .neutral: return Color.primary.opacity(0.08)
        case .accent: return Color.accentColor.opacity(0.22)
        }
    }
}
