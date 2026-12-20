import AppKit
import NitsPlatform

@MainActor
final class StatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let panel: MenuBarPanel
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var escapeMonitor: Any?

    init(model: DisplayListModel, brightness: BrightnessManager) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        panel = MenuBarPanel(model: model, brightness: brightness)
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "display", accessibilityDescription: "Nits")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(togglePanel(_:))
            button.toolTip = "Nits"
            button.setAccessibilityLabel("Nits")
            button.setAccessibilityHelp("Open the Nits display panel")
        }

        panel.onDismiss = { [weak self] in self?.hidePanel() }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in
                self?.hidePanel()
            }
        }
    }

    @objc private func togglePanel(_ sender: Any?) {
        if panel.isVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }

    func showPanel() {
        guard !panel.isVisible else { return }
        // The status item stays clickable while the app is hidden, but the
        // panel lives in a hidden app's window list. Unhide so showing works.
        NSApp.unhide(nil)
        // An accessory app still has no Dock tile when active. Activating is
        // what lets the nonactivating panel become key so Escape reaches it.
        if !NSApp.isActive {
            NSApp.activate()
        }

        guard let button = statusItem.button, let buttonWindow = button.window else { return }
        let buttonRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        panel.positionBelow(buttonRect: buttonRect, screen: buttonWindow.screen)
        panel.orderFrontRegardless()
        panel.makeKey()

        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            let location = NSEvent.mouseLocation
            // Let clicks in the panel and on the status item through: the status
            // item's own action performs the toggle and must not race the monitor.
            if self.panel.frame.contains(location) || self.statusItemContains(location) {
                return event
            }
            self.hidePanel()
            return event
        }

        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, event.keyCode == 53 else { return event }
            self.hidePanel()
            return nil
        }
    }

    private func hidePanel() {
        panel.orderOut(nil)
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
        if let escapeMonitor {
            NSEvent.removeMonitor(escapeMonitor)
            self.escapeMonitor = nil
        }
    }

    private func statusItemContains(_ location: NSPoint) -> Bool {
        guard let button = statusItem.button, let window = button.window else { return false }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        return rect.contains(location)
    }
}
