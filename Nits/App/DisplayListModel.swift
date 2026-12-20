import Observation
import NitsPlatform

@MainActor
@Observable
final class DisplayListModel {
    private(set) var displays: [ConnectedDisplay] = []
    private var monitor: DisplayConfigurationMonitor?

    func start() {
        refresh()
        guard monitor == nil else { return }
        monitor = DisplayConfigurationMonitor(debounce: 0.4) { [weak self] in
            self?.refresh()
        }
    }

    func stop() {
        monitor = nil
    }

    func refresh() {
        displays = DisplayAPI.snapshot()
    }
}
