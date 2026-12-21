import AppKit
import NitsPlatform

@MainActor
final class StatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let panel: MenuBarPanel
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var escapeMonitor: Any?
    private var lastStatusItemFrame: NSRect?

    init(model: DisplayListModel, brightness: BrightnessManager) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        panel = MenuBarPanel(model: model, brightness: brightness)
        super.init()

        if let button = statusItem.button {
            button.image = Self.statusItemImage()
            button.target = self
            button.action = #selector(togglePanel(_:))
            button.toolTip = "Nits"
            button.setAccessibilityLabel("Nits")
            button.setAccessibilityHelp("Open the Nits display panel")
        }

        panel.onDismiss = { [weak self] in self?.hidePanel() }
    }

    @objc private func togglePanel(_ sender: Any?) {
        if panel.isVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }

    func showPanel() {
        guard !panel.isVisible else {
            panel.makeKey()
            return
        }
        // The status item stays clickable while the app is hidden, but the
        // panel lives in a hidden app's window list. Unhide so showing works.
        NSApp.unhide(nil)
        // An accessory app still has no Dock tile when active. Activating is
        // what lets the nonactivating panel become key so Escape reaches it.
        if !NSApp.isActive {
            NSApp.activate()
        }

        if let anchor = statusItemAnchor() {
            panel.positionBelow(buttonRect: anchor.rect, screen: anchor.screen)
        } else if let screen = NSScreen.main {
            // The status item's window is briefly unavailable around launch
            // and after display changes. Show the panel under the menu bar
            // anyway instead of dropping the click on the floor.
            panel.positionBelow(
                buttonRect: Self.fallbackStatusItemRect(on: screen),
                screen: screen
            )
        }
        panel.orderFrontRegardless()
        panel.makeKey()
        // Activation can finish after the first makeKey. Retry once on the
        // next turn so Escape and Command shortcuts reliably reach the panel.
        if !panel.isKeyWindow {
            Task { @MainActor [weak self] in
                guard let self, self.panel.isVisible, !self.panel.isKeyWindow else { return }
                self.panel.makeKey()
            }
        }
        installDismissMonitors()
    }

    private func hidePanel() {
        panel.orderOut(nil)
        removeDismissMonitors()
    }

    /// Dismissal monitors live only while the panel is visible. Keeping the
    /// global monitor off otherwise means clicks that happen before the panel
    /// exists can never queue a hide that lands after a later show.
    private func installDismissMonitors() {
        removeDismissMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            // Read the location now: by the time a task hops to the main actor
            // the pointer may have moved. The status item's own click reaches
            // this monitor because the menu bar host dispatches it, so it must
            // be recognised as an in-app click rather than an outside click.
            let location = NSEvent.mouseLocation
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.hidePanelIfClickIsOutside(location)
                }
            } else {
                Task { @MainActor in
                    self?.hidePanelIfClickIsOutside(location)
                }
            }
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            self.hidePanelIfClickIsOutside(NSEvent.mouseLocation)
            return event
        }

        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, event.keyCode == 53 else { return event }
            self.hidePanel()
            return nil
        }
    }

    private func removeDismissMonitors() {
        for monitor in [globalClickMonitor, localClickMonitor, escapeMonitor] {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
        }
        globalClickMonitor = nil
        localClickMonitor = nil
        escapeMonitor = nil
    }

    private func hidePanelIfClickIsOutside(_ location: NSPoint) {
        let shouldHide = MenuBarPanelHitTesting.shouldDismiss(
            clickAt: location,
            panelFrame: panel.frame,
            statusItemFrame: currentStatusItemFrame() ?? .null
        )
        if shouldHide {
            hidePanel()
        }
    }

    private func statusItemAnchor() -> (rect: NSRect, screen: NSScreen?)? {
        guard let button = statusItem.button, let window = button.window else { return nil }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        guard !rect.isEmpty else { return nil }
        lastStatusItemFrame = rect
        return (rect, window.screen)
    }

    /// Falls back to the last known status item position, so a click still
    /// counts as a status item click while its window is unavailable.
    private func currentStatusItemFrame() -> NSRect? {
        if let button = statusItem.button, let window = button.window {
            let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
            if !rect.isEmpty {
                lastStatusItemFrame = rect
                return rect
            }
        }
        return lastStatusItemFrame
    }

    private static func statusItemImage() -> NSImage? {
        // Without an explicit symbol configuration the status bar gets an
        // NSSymbolImageRep that it fails to rasterize, leaving a blank but
        // reserved slot that cannot be clicked.
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let image = NSImage(systemSymbolName: "display", accessibilityDescription: "Nits")?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }

    private static func fallbackStatusItemRect(on screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        return NSRect(x: visible.maxX - 24, y: visible.maxY, width: 24, height: 24)
    }
}
