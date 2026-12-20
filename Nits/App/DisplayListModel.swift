import Observation
import NitsCore
import NitsPlatform

@MainActor
@Observable
final class DisplayListModel {
    private(set) var displays: [ConnectedDisplay] = []
    let resolution: ResolutionModel
    let memory: DisplayMemoryManager
    let builtInDisplay: BuiltInDisplayController
    private var monitor: DisplayConfigurationMonitor?

    init(
        memory: DisplayMemoryManager = DisplayMemoryManager(),
        builtInDisplay: BuiltInDisplayController = BuiltInDisplayController()
    ) {
        self.memory = memory
        self.builtInDisplay = builtInDisplay
        resolution = ResolutionModel()
        resolution.onDisplaysChanged = { [weak self] in
            self?.refresh()
        }
    }

    func start() {
        refresh()
        memory.start()
        builtInDisplay.start()
        guard monitor == nil else { return }

        monitor = DisplayConfigurationMonitor(
            debounce: 0.4,
            retryPolicy: .standard,
            isApplying: { [weak memory, weak builtInDisplay] in
                (memory?.suppressesConfigurationEvents ?? false)
                    || (builtInDisplay?.isApplying ?? false)
            },
            validate: {
                DisplayAPI.snapshot().contains { $0.isActive && !$0.modes.isEmpty }
            }
        ) { [weak self] in
            guard let self else { return }
            self.refresh()
            self.handleConfigurationChange()
        }
    }

    func stop() {
        builtInDisplay.stop()
        monitor = nil
    }

    func prepareForTermination() {
        builtInDisplay.prepareForTermination()
    }

    func refresh() {
        displays = DisplayAPI.snapshot()
        builtInDisplay.refresh()
    }

    private func handleConfigurationChange() {
        Task { [weak self] in
            guard let self else { return }
            await self.memory.handleConfigurationChange()
            self.builtInDisplay.evaluate()
        }
    }
}
