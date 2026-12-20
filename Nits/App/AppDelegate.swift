import AppKit
import NitsPlatform

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = DisplayListModel()
    private var statusItemController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItemController = StatusItemController(model: model)
        model.start()
        UpdaterController.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.prepareForTermination()
        model.stop()
    }
}
