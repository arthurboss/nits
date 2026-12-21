import NitsPlatform
import SwiftUI

/// Status and grant control for the 2% keyboard brightness step.
///
/// Shared by Settings and the menu bar panel. When Accessibility is granted the
/// tap is active and the keys step in 2%; otherwise macOS keeps its 16 levels
/// and the button takes the user to the system toggle.
struct BrightnessKeyAccessRow: View {
    enum Style {
        case settings
        case panel
    }

    var monitor: BrightnessKeyMonitor
    var style: Style = .settings

    private var isSettings: Bool { style == .settings }

    private var title: LocalizedStringKey {
        "2% brightness keys"
    }

    private var subtitle: LocalizedStringKey {
        monitor.isTrusted
            ? "Keyboard keys move brightness in 2% steps."
            : "Uses macOS's 16 levels. Grant Accessibility to step in 2%."
    }

    var body: some View {
        HStack(spacing: isSettings ? 12 : 8) {
            IconTile(
                systemImage: "keyboard",
                tint: monitor.isTrusted ? Color.accentColor : Color.secondary,
                size: isSettings ? 30 : 26
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(isSettings ? .body.weight(.medium) : .caption.weight(.medium))
                Text(subtitle)
                    .font(isSettings ? .caption : .caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(isSettings ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            accessory
        }
        .padding(.vertical, isSettings ? 2 : 0)
    }

    @ViewBuilder
    private var accessory: some View {
        if monitor.isTrusted {
            BadgeView(text: "2% steps", style: .accent)
                .accessibilityLabel("Keyboard brightness keys use 2% steps")
        } else {
            Button("Enable…") {
                BrightnessKeyAccess.requestTrustPrompt()
                BrightnessKeyAccess.openAccessibilitySettings()
            }
            .controlSize(.small)
            .buttonStyle(.bordered)
            .help("Grant Accessibility access so the brightness keys use 2% steps")
        }
    }
}
