import AppKit
import CoreGraphics
import Foundation
import NitsCore
import Observation

/// Intercepts the keyboard brightness keys and turns them into 2% steps.
///
/// Physical presses arrive as `NX_SYSDEFINED` events and synthetic presses as
/// `.keyDown` with key codes 144/145; both are consumed here so macOS does not
/// also move its own 16 hardware levels. The handler reports whether a display
/// can be adjusted: with no target the events pass through and macOS keeps
/// handling the keys.
///
/// The tap needs Accessibility access. `start()` checks trust and installs the
/// tap when available, then polls so granting access while Nits runs takes
/// effect without a relaunch.
@MainActor
@Observable
public final class BrightnessKeyMonitor {
    /// Whether the process is trusted for Accessibility and may install a tap.
    public private(set) var isTrusted = false
    /// Whether the event tap is installed and enabled.
    public private(set) var isActive = false

    /// Whether a display is available to receive a step. Checked before an
    /// event is consumed so the system still handles keys when Nits cannot.
    @ObservationIgnored
    public var canStep: (@MainActor () -> Bool)?
    /// Applies one step in the decoded direction.
    @ObservationIgnored
    public var onStep: (@MainActor (BrightnessKeyDirection) -> Void)?

    private static let eventMask: CGEventMask =
        (CGEventMask(1) << CGEventMask(nxSystemDefinedEventType))
        | (CGEventMask(1) << CGEventMask(CGEventType.keyDown.rawValue))
    private static let trustPollInterval: Duration = .seconds(2)
    /// Suppresses duplicate repeat events without slowing a held key.
    private static let repeatGuard: TimeInterval = 0.012

    @ObservationIgnored
    private var tap: CFMachPort?
    @ObservationIgnored
    private var runLoopSource: CFRunLoopSource?
    @ObservationIgnored
    private var trustTask: Task<Void, Never>?
    @ObservationIgnored
    private var lastStepTime: TimeInterval = 0
    @ObservationIgnored
    private var lastDirection: BrightnessKeyDirection?

    public init() {}

    // MARK: - Lifecycle

    public func start() {
        guard trustTask == nil else { return }
        refreshTrust()
        trustTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.trustPollInterval)
                guard !Task.isCancelled else { break }
                self?.refreshTrust()
            }
        }
    }

    public func stop() {
        trustTask?.cancel()
        trustTask = nil
        removeTap()
        isActive = false
    }

    /// Re-reads trust and installs or removes the tap. Called at launch, on the
    /// poll timer, and when the menu bar panel opens.
    public func refreshTrust() {
        let trusted = BrightnessKeyAccess.isTrusted
        isTrusted = trusted
        if trusted {
            installTapIfNeeded()
        } else {
            removeTap()
        }
        isActive = tap != nil
    }

    // MARK: - Tap

    private func installTapIfNeeded() {
        guard tap == nil else { return }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: Self.eventMask,
            callback: brightnessKeyTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }

        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func removeTap() {
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        runLoopSource = nil
        tap = nil
    }

    // MARK: - Event handling

    fileprivate func reenableTapAfterSystemDisable() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        isActive = tap != nil
    }

    /// Applies a decoded event. Returns whether it was consumed; without an
    /// adjustable display the event passes through to macOS.
    fileprivate func handleKeyEvent(_ event: BrightnessKeyEvent) -> Bool {
        guard hasStepTarget else { return false }
        if event.phase == .keyDown {
            apply(event)
        }
        return true
    }

    private var hasStepTarget: Bool {
        canStep?() ?? false
    }

    private func apply(_ event: BrightnessKeyEvent) {
        let now = ProcessInfo.processInfo.systemUptime
        if event.isRepeat,
           event.direction == lastDirection,
           now - lastStepTime < Self.repeatGuard {
            return
        }
        lastStepTime = now
        lastDirection = event.direction
        onStep?(event.direction)
    }
}

private let nxSystemDefinedEventType: UInt32 = 14

private enum BrightnessKeyTapDisposition: Sendable {
    case passThrough
    case reenableTap
    case key(BrightnessKeyEvent)
}

private func brightnessKeyTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<BrightnessKeyMonitor>.fromOpaque(refcon).takeUnretainedValue()

    switch brightnessKeyTapDisposition(type: type, event: event) {
    case .passThrough:
        return Unmanaged.passUnretained(event)
    case .reenableTap:
        MainActor.assumeIsolated {
            monitor.reenableTapAfterSystemDisable()
        }
        return Unmanaged.passUnretained(event)
    case .key(let decoded):
        let consumed = MainActor.assumeIsolated {
            monitor.handleKeyEvent(decoded)
        }
        return consumed ? nil : Unmanaged.passUnretained(event)
    }
}

/// Decodes outside the main actor so only a Sendable event crosses into it.
private func brightnessKeyTapDisposition(
    type: CGEventType,
    event: CGEvent
) -> BrightnessKeyTapDisposition {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        return .reenableTap
    }

    if type.rawValue == nxSystemDefinedEventType {
        guard let nsEvent = NSEvent(cgEvent: event),
              nsEvent.type == .systemDefined,
              nsEvent.subtype.rawValue == BrightnessKeyDecoder.systemDefinedSubtype,
              let decoded = BrightnessKeyDecoder.systemDefinedEvent(data1: nsEvent.data1)
        else { return .passThrough }
        return .key(decoded)
    }

    if type == .keyDown {
        guard let nsEvent = NSEvent(cgEvent: event),
              let decoded = BrightnessKeyDecoder.keyDown(
                keyCode: nsEvent.keyCode,
                isRepeat: nsEvent.isARepeat
              )
        else { return .passThrough }
        return .key(decoded)
    }

    return .passThrough
}
