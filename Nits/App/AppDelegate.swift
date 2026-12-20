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
