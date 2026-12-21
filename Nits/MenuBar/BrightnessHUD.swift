import AppKit
import NitsPlatform
import SwiftUI

/// Observable state for the HUD. Keeping one model lets the hosting view stay
/// alive across updates instead of rebuilding the SwiftUI tree on every slider
/// tick, which also keeps the glass surface from being re-laid-out.
@MainActor
@Observable
final class BrightnessHUDModel {
    var state: DisplayBrightnessState?
}

/// Small non-activating HUD shown while the user changes brightness.
/// The system OSD is unreliable on Tahoe, so Nits draws its own.
@MainActor
final class BrightnessHUDController {
    private let model = BrightnessHUDModel()
    private var panel: NSPanel?
    private var hosting: NSHostingController<BrightnessHUDView>?
    private var hideTask: Task<Void, Never>?
    private var hideGeneration = 0

    func show(_ state: DisplayBrightnessState) {
        let panel = existingPanel()
        // Synchronous and O(1): the HUD value must never wait for hardware,
        // gamma, or DDC work triggered by the same change.
        model.state = state

        if let screen = screen(for: state.displayID) {
            let size = panel.frame.size
            let origin = NSPoint(
                x: screen.frame.midX - size.width / 2,
                y: screen.visibleFrame.minY + 110
            )
            panel.setFrameOrigin(origin)
        }
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }

        scheduleHide()
    }

    func hide() {
        hideGeneration &+= 1
        hideTask?.cancel()
        hideTask = nil
        panel?.orderOut(nil)
    }

    /// Rapid slider ticks keep resetting the timer; the panel is ordered out
    /// only once the user has been idle for the full interval.
    private func scheduleHide() {
        hideGeneration &+= 1
        let generation = hideGeneration
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled, let self, self.hideGeneration == generation else { return }
            self.panel?.orderOut(nil)
        }
    }

    private func existingPanel() -> NSPanel {
        if let panel { return panel }
        let hosting = NSHostingController(rootView: BrightnessHUDView(model: model))
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 284, height: 100),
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

    private func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return false }
            return number.uint32Value == displayID
        } ?? NSScreen.main
    }
}

private struct BrightnessHUDView: View {
    var model: BrightnessHUDModel

    var body: some View {
        let state = model.state
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: icon(for: state))
                    .font(.system(size: 18, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: 36, height: 36)
                    .background(
                        Color.primary.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: state?.name ?? String(localized: "Brightness"))
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text(verbatim: detail(for: state))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text("\(state?.percentage ?? 0)%")
                    .font(.title2.monospacedDigit().weight(.semibold))
            }
            hudBar(state?.combined ?? 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 284, height: 100)
        .floatingSurface(cornerRadius: 22)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        // The HUD mirrors the slider; animating digits or the progress bar
        // would make it trail behind the real value.
        .transaction { transaction in
            transaction.animation = nil
        }
    }

    private func hudBar(_ value: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(Color.primary.opacity(0.78))
                    .frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    private func icon(for state: DisplayBrightnessState?) -> String {
        guard let state else { return "sun.max" }
        if state.isBlackout { return "moon.fill" }
        switch state.route {
        case .displayServices: return "sun.max.fill"
        case .ddc: return "display"
        case .gamma, .overlay: return "circle.lefthalf.filled"
        case .unsupported: return "display.trianglebadge.exclamationmark"
        }
    }

    private func detail(for state: DisplayBrightnessState?) -> String {
        guard let state else { return "" }
        if state.isPanelOff { return String(localized: "Panel off (DDC)") }
        if state.isBlackout { return String(localized: "Blackout (backlight on)") }
        return state.route.label
    }
}
