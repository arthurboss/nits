import AppKit
import NitsPlatform
import SwiftUI

/// Small non-activating HUD shown while the user drags a brightness slider.
/// The system OSD is unreliable on Tahoe, so Nits draws its own.
@MainActor
final class BrightnessHUDController {
    private var panel: NSPanel?
    private var hosting: NSHostingController<BrightnessHUDView>?
    private var hideTask: Task<Void, Never>?

    func show(_ state: DisplayBrightnessState) {
        let panel = existingPanel()
        hosting?.rootView = BrightnessHUDView(state: state)

        if let screen = NSScreen.main {
            let size = panel.frame.size
            let origin = NSPoint(
                x: screen.frame.midX - size.width / 2,
                y: screen.visibleFrame.minY + 110
            )
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()

        hideTask?.cancel()
        hideTask = Task { [weak panel] in
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled else { return }
            panel?.orderOut(nil)
        }
    }

    func hide() {
        hideTask?.cancel()
        panel?.orderOut(nil)
    }

    private func existingPanel() -> NSPanel {
        if let panel { return panel }
        let hosting = NSHostingController(rootView: BrightnessHUDView(state: nil))
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 92),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.contentViewController = hosting
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        self.hosting = hosting
        self.panel = panel
        return panel
    }
}

private struct BrightnessHUDView: View {
    let state: DisplayBrightnessState?

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: state?.name ?? String(localized: "Brightness"))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Text(verbatim: detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text("\(state?.percentage ?? 0)%")
                    .font(.title3.monospacedDigit().weight(.medium))
                    .contentTransition(.numericText())
            }
            ProgressView(value: state?.combined ?? 0, total: 1)
                .tint(.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(width: 260, height: 92)
        .floatingSurface(cornerRadius: 18)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    private var icon: String {
        guard let state else { return "sun.max" }
        if state.isBlackout { return "moon.fill" }
        switch state.route {
        case .displayServices: return "sun.max.fill"
        case .ddc: return "display"
        case .gamma, .overlay: return "circle.lefthalf.filled"
        case .unsupported: return "display.trianglebadge.exclamationmark"
        }
    }

    private var detail: String {
        guard let state else { return "" }
        if state.isPanelOff { return String(localized: "Panel off (DDC)") }
        if state.isBlackout { return String(localized: "Blackout (backlight on)") }
        return state.route.label
    }
}
