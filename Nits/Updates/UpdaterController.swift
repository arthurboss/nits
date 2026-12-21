import Foundation
import Sparkle

@MainActor
final class UpdaterController: NSObject, SPUUpdaterDelegate {
    static let shared = UpdaterController()

    /// Whether a newer valid update is available and not yet being installed.
    private(set) var isUpdateAvailable = false {
        didSet {
            guard isUpdateAvailable != oldValue else { return }
            onUpdateAvailabilityChange?(isUpdateAvailable)
        }
    }

    /// Called after `isUpdateAvailable` changes. Set this before `start()`.
    var onUpdateAvailabilityChange: ((Bool) -> Void)?

    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false,
        updaterDelegate: self,
        userDriverDelegate: nil
    )

    private override init() {
        super.init()
    }

    var canCheckForUpdates: Bool {
        controller.updater.canCheckForUpdates
    }

    func start() {
        guard let publicKey = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
              !publicKey.isEmpty
        else { return }
        controller.startUpdater()
    }

    func checkForUpdates() {
        guard canCheckForUpdates else { return }
        controller.checkForUpdates(nil)
    }

    // MARK: - SPUUpdaterDelegate

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        isUpdateAvailable = true
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        isUpdateAvailable = false
    }

    func updater(_ updater: SPUUpdater, didDownloadUpdate item: SUAppcastItem) {
        isUpdateAvailable = true
    }

    func updater(
        _ updater: SPUUpdater,
        userDidMake choice: SPUUserUpdateChoice,
        forUpdate updateItem: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        // Skipping a release means the dot should not keep advertising it.
        // Dismissing only postpones the reminder, so the dot stays.
        if choice == .skip {
            isUpdateAvailable = false
        }
    }

    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        isUpdateAvailable = false
    }
}
