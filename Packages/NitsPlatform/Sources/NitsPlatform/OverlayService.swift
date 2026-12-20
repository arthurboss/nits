import AppKit
import CoreGraphics

/// Black, click-through overlay windows for displays where gamma dimming is
/// ignored (AirPlay, DisplayLink, virtual panels). One window per `NSScreen`,
/// above normal windows and below nothing else.
@MainActor
public final class OverlayService {
    private var windows: [CGDirectDisplayID: NSWindow] = [:]

    public init() {}

    public func show(factor: Double, for displayID: CGDirectDisplayID) {
        let alpha = 1 - min(1, max(0, factor))
        guard alpha > 0.001 else {
            hide(for: displayID)
            return
        }
        guard let screen = screen(for: displayID) else { return }

        let window = windows[displayID] ?? makeWindow(for: screen, displayID: displayID)
        windows[displayID] = window
        window.setFrame(screen.frame, display: false)
        window.alphaValue = alpha
        window.orderFrontRegardless()
    }

    public func hide(for displayID: CGDirectDisplayID) {
        windows.removeValue(forKey: displayID)?.orderOut(nil)
    }

    public func hideAll() {
        for window in windows.values {
            window.orderOut(nil)
        }
        windows.removeAll()
    }

    public func hasOverlay(for displayID: CGDirectDisplayID) -> Bool {
        windows[displayID] != nil
    }

    /// Re-fits overlays after a resolution or arrangement change.
    public func repositionAll() {
        for (displayID, window) in windows {
            guard let screen = screen(for: displayID) else {
                hide(for: displayID)
                continue
            }
            window.setFrame(screen.frame, display: false)
        }
    }

    private func makeWindow(for screen: NSScreen, displayID: CGDirectDisplayID) -> NSWindow {
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .black
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isMovable = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.contentView = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        window.contentView?.wantsLayer = true
        window.contentView?.layer?.backgroundColor = NSColor.black.cgColor
        return window
    }

    private func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return false }
            return number.uint32Value == displayID
        }
    }
}
