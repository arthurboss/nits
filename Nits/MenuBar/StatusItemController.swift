import AppKit
import NitsPlatform

@MainActor
final class StatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let panel: MenuBarPanel
    private let brightnessKeys: BrightnessKeyMonitor
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var escapeMonitor: Any?
    private var updateAvailable = false
    private var lastStatusItemFrame: NSRect?

    init(
        model: DisplayListModel,
        brightness: BrightnessManager,
        brightnessKeys: BrightnessKeyMonitor,
        sleepPrevention: DisplaySleepPrevention
    ) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.brightnessKeys = brightnessKeys
        panel = MenuBarPanel(
            model: model,
            brightness: brightness,
            brightnessKeys: brightnessKeys,
            sleepPrevention: sleepPrevention
        )
        super.init()

        if let button = statusItem.button {
            applyIcon(to: button, updateAvailable: false)
            button.target = self
            button.action = #selector(togglePanel(_:))
        }

        panel.onDismiss = { [weak self] in self?.hidePanel() }
    }

    /// Shows or hides the update-available dot on the status item.
    func setUpdateAvailable(_ available: Bool) {
        guard updateAvailable != available else { return }
        updateAvailable = available
        guard let button = statusItem.button else { return }
        applyIcon(to: button, updateAvailable: available)
    }

    private func applyIcon(to button: NSStatusBarButton, updateAvailable: Bool) {
        let description = StatusItemIcon.accessibilityDescription(updateAvailable: updateAvailable)
        button.image = StatusItemIcon.image(updateAvailable: updateAvailable)
        button.toolTip = description
        button.setAccessibilityLabel(description)
        button.setAccessibilityHelp(
            updateAvailable
                ? "Open the Nits display panel. A new version of Nits is available."
                : "Open the Nits display panel"
        )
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
        // The user may have granted Accessibility since the last poll.
        brightnessKeys.refreshTrust()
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

    private static func fallbackStatusItemRect(on screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        return NSRect(x: visible.maxX - 24, y: visible.maxY, width: 24, height: 24)
    }
}
