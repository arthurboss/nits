import AppKit
import NitsPlatform

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = DisplayListModel()
    let brightness = BrightnessManager()
    let brightnessKeys = BrightnessKeyMonitor()
    let sleepPrevention = DisplaySleepPrevention()
    private let singleInstance = SingleInstanceGuard()
    private let launchAtLogin = LaunchAtLogin()
    private var isPrimaryInstance = false
    private var statusItemController: StatusItemController?
    private var hud: BrightnessHUDController?

    /// Runs before any scene is created. Enforces a single instance and sets
    /// the accessory policy so the app never flashes a Dock tile or window.
    /// `LSUIElement` covers double-click launches from a bundle; setting the
    /// policy here also covers Xcode debug launches and running the executable
    /// outside a proper `.app`.
    func applicationWillFinishLaunching(_ notification: Notification) {
        applyMenuBarOnlyPolicy()

        guard singleInstance.acquire() else {
            // Another copy owns the menu bar surface. Hand focus to it and
            // leave without creating a status item or window.
            singleInstance.activateOtherInstance()
            NSApp.terminate(nil)
            return
        }

        if let otherInstance = singleInstance.otherInstance {
            // A copy that predates the instance lock is already running.
            singleInstance.release()
            _ = otherInstance.activate(options: [])
            NSApp.terminate(nil)
            return
        }

        isPrimaryInstance = true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard isPrimaryInstance else { return }
        applyMenuBarOnlyPolicy()
        launchAtLogin.reconcile()
        sleepPrevention.start()

        let hud = BrightnessHUDController()
        self.hud = hud
        brightness.onBrightnessChange = { state in
            hud.show(state)
        }

        // Display transactions must not overlap DDC/I2C traffic.
        let quiesce: @MainActor () async -> Void = { [weak brightness] in
            await brightness?.suspendDDC()
        }
        let quiesceBlocking: @MainActor () -> Void = { [weak brightness] in
            brightness?.suspendDDCBlocking()
        }
        let resume: @MainActor () -> Void = { [weak brightness] in
            brightness?.resumeDDC()
        }
        model.builtInDisplay.ddcQuiesce = quiesce
        model.builtInDisplay.ddcQuiesceBlocking = quiesceBlocking
        model.builtInDisplay.ddcResume = resume
        model.resolution.ddcQuiesce = quiesce
        model.resolution.ddcResume = resume

        let statusItemController = StatusItemController(
            model: model,
            brightness: brightness,
            brightnessKeys: brightnessKeys,
            sleepPrevention: sleepPrevention
        )
        self.statusItemController = statusItemController
        UpdaterController.shared.onUpdateAvailabilityChange = { [weak statusItemController] available in
            statusItemController?.setUpdateAvailable(available)
        }
        model.start()
        Task { await brightness.start() }

        // With Accessibility access the tap applies 2% steps itself; without
        // it macOS keeps handling the keys and Nits adopts the 16 levels.
        // `canStep` keeps keys with no adjustable display passing through.
        brightnessKeys.canStep = { [weak brightness] in
            brightness?.keyTargetDisplayID != nil
        }
        brightnessKeys.onStep = { [weak brightness] direction in
            brightness?.stepForBrightnessKey(direction)
        }
        brightnessKeys.start()

        UpdaterController.shared.start()

        dismissRestoredWindows()
        // Some restoration paths materialize a window just after the delegate
        // callback, so run the cleanup once more on the next turn of the loop.
        Task { @MainActor in
            self.dismissRestoredWindows()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hud?.hide()
        brightnessKeys.stop()
        sleepPrevention.stop()
        brightness.stop()
        model.prepareForTermination()
        model.stop()
        singleInstance.release()
    }

    /// Menu-bar-only app: closing the last window never quits. Quitting is
    /// explicit, from the panel footer or Command Q.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Reopening the app (for example from Finder or Launchpad) surfaces the
    /// menu-bar panel instead of creating a window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            statusItemController?.showPanel()
        }
        return true
    }

    private func applyMenuBarOnlyPolicy() {
        NSApp.setActivationPolicy(.accessory)
    }

    /// The status item is the only intended launch surface. A Settings window
    /// restored from a previous session is dismissed right after launch.
    /// Status bar and panel windows are kept: closing the status bar window
    /// would blank and disable the menu bar item.
    private func dismissRestoredWindows() {
        for window in NSApp.windows {
            let shouldDismiss = AppWindowDismissal.shouldDismiss(
                isVisible: window.isVisible,
                isMenuBarPanel: window is MenuBarPanel,
                className: NSStringFromClass(type(of: window))
            )
            if shouldDismiss {
                window.close()
            }
        }
    }
}
