import AppKit
import NitsPlatform

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = DisplayListModel()
    let brightness = BrightnessManager()
    private var statusItemController: StatusItemController?
    private var hud: BrightnessHUDController?

    func applicationDidFinishLaunching(_ notification: Notification) {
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

        statusItemController = StatusItemController(model: model, brightness: brightness)
        model.start()
        Task { await brightness.start() }
        UpdaterController.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hud?.hide()
        brightness.stop()
        model.prepareForTermination()
        model.stop()
    }
}
