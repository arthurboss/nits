import AppKit
import NitsPlatform

@MainActor
final class StatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let panel: MenuBarPanel
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?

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
        }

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

    private func showPanel() {
        guard let button = statusItem.button, let buttonWindow = button.window else { return }
        let buttonRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        panel.positionBelow(buttonRect: buttonRect)
        panel.orderFrontRegardless()
        panel.makeKey()

        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            if !self.panel.frame.contains(NSEvent.mouseLocation) {
                self.hidePanel()
            }
            return event
        }
    }

    private func hidePanel() {
        panel.orderOut(nil)
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
    }
}
