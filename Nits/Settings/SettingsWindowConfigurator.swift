import AppKit
import SwiftUI

/// Applies menu-bar-only window rules to the window SwiftUI creates for the
/// `Settings` scene.
///
/// An accessory app has no Dock tile, so a minimized Settings window would be
/// hard to recover. Removing the minimize control leaves closing as the only
/// way to dismiss it, and closing keeps Nits running in the menu bar because
/// `applicationShouldTerminateAfterLastWindowClosed` is false. The window is
/// also marked non-restorable so it never reappears on the next launch.
struct SettingsWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = WindowProbeView()
        view.onWindowChange = { window in
            guard let window else { return }
            window.styleMask.remove(.miniaturizable)
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.tabbingMode = .disallowed
            window.collectionBehavior.insert(.moveToActiveSpace)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Reports the window the hosted Settings view was attached to.
private final class WindowProbeView: NSView {
    var onWindowChange: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?(window)
    }
}
