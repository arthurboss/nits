import AppKit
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
    private var wakeObserver: NSObjectProtocol?
    private var screenParametersObserver: NSObjectProtocol?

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
        resolution.onUserModeApplied = { [weak self] display in
            guard let self, self.memory.isRemembering(display.identity) else { return }
            // The callback runs after `refresh()`, so the snapshot sees the new mode.
            self.memory.saveCurrentMode(for: display.identity, userInitiated: true)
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
            validate: { [weak builtInDisplay] in
                DisplayConfigurationReadiness.shouldReact(
                    activeDisplaysWithModes: DisplayAPI.snapshot()
                        .filter { $0.isActive && !$0.modes.isEmpty }
                        .count,
                    builtIn: builtInDisplay?.presence.first { $0.kind == .builtIn },
                    builtInParked: builtInDisplay?.isBuiltInParked ?? false
                )
            }
        ) { [weak self] in
            self?.handleConfigurationChange()
        }
        observeWake()
        observeScreenParameters()
    }

    func stop() {
        builtInDisplay.stop()
        monitor = nil
        memory.stop()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        if let screenParametersObserver {
            NotificationCenter.default.removeObserver(screenParametersObserver)
            self.screenParametersObserver = nil
        }
    }

    /// Reconfiguration callbacks do not fire for every wake, and hidden HiDPI
    /// modes are often dropped by macOS across sleep. Run the same restore path.
    private func observeWake() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleConfigurationChange()
            }
        }
    }

    /// A second, independent trigger for unplug bursts. `CGDisplayRegisterReconfigurationCallback`
    /// does not always deliver an end callback, and the monitor drops events while
    /// another display transaction is in flight. `didChangeScreenParameters` reaches
    /// the app on every top-level screen change.
    private func observeScreenParameters() {
        guard screenParametersObserver == nil else { return }
        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleConfigurationChange()
            }
        }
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
            self.refresh()
            await self.memory.handleConfigurationChange()
            // The restore transaction suppresses its own callbacks; refresh so the
            // panel shows the mode the memory manager just applied.
            self.refresh()
            self.builtInDisplay.evaluate()
        }
    }
}
