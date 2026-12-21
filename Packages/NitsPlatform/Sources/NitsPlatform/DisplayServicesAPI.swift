import CoreGraphics
import Darwin
import Foundation

/// Runtime shims for the private DisplayServices framework, which lives in the
/// dyld shared cache on macOS 26+. Every symbol is optional: if one disappears
/// in a future OS the caller degrades to DDC, gamma, or nothing.
public enum DisplayServicesAPI {
    public static let appleVendorID: UInt32 = 0x0610

    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias SetBrightnessSmooth = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChangeBrightness = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias FlagForDisplay = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias AmbientLightEnabled = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<UInt8>) -> Int32

    /// CFNotificationCenter-style callback used by the private brightness
    /// change notifications. The observer slot carries the display ID.
    private typealias BrightnessChangeCallback = @convention(c) (
        UnsafeMutableRawPointer?,
        UInt,
        UnsafeMutableRawPointer?,
        UnsafeRawPointer?,
        CFDictionary?
    ) -> Void

    private typealias RegisterBrightnessChangeNotifications = @convention(c) (
        CGDirectDisplayID,
        UInt32,
        BrightnessChangeCallback?
    ) -> Int32
    private typealias UnregisterBrightnessChangeNotifications = @convention(c) (
        CGDirectDisplayID,
        UInt32
    ) -> Int32

    nonisolated(unsafe) private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
        RTLD_LAZY
    )

    private static let getBrightness: GetBrightness? = symbol("DisplayServicesGetBrightness", as: GetBrightness.self)
    private static let setBrightness: SetBrightness? = symbol("DisplayServicesSetBrightness", as: SetBrightness.self)
    private static let setBrightnessSmooth: SetBrightnessSmooth? = symbol("DisplayServicesSetBrightnessSmooth", as: SetBrightnessSmooth.self)
    private static let getLinearBrightness: GetBrightness? = symbol("DisplayServicesGetLinearBrightness", as: GetBrightness.self)
    private static let setLinearBrightness: SetBrightness? = symbol("DisplayServicesSetLinearBrightness", as: SetBrightness.self)
    private static let canChangeBrightnessSymbol: CanChangeBrightness? = symbol("DisplayServicesCanChangeBrightness", as: CanChangeBrightness.self)
    private static let isBuiltInDisplaySymbol: FlagForDisplay? = symbol("DisplayServicesIsBuiltInDisplay", as: FlagForDisplay.self)
    private static let hasBrightnessButtonsSymbol: FlagForDisplay? = symbol("DisplayServicesHasBrightnessButtons", as: FlagForDisplay.self)
    private static let ambientLightEnabledSymbol: AmbientLightEnabled? = symbol("DisplayServicesAmbientLightCompensationEnabled", as: AmbientLightEnabled.self)
    private static let registerBrightnessChangeSymbol: RegisterBrightnessChangeNotifications? = symbol(
        "DisplayServicesRegisterForBrightnessChangeNotifications",
        as: RegisterBrightnessChangeNotifications.self
    )
    private static let unregisterBrightnessChangeSymbol: UnregisterBrightnessChangeNotifications? = symbol(
        "DisplayServicesUnregisterForBrightnessChangeNotifications",
        as: UnregisterBrightnessChangeNotifications.self
    )

    private static let observers = BrightnessObserverRegistry()

    public static var isAvailable: Bool { handle != nil }

    public static func brightness(for displayID: CGDirectDisplayID) -> Float? {
        guard let getBrightness else { return nil }
        var value: Float = 0
        guard getBrightness(displayID, &value) == 0 else { return nil }
        return value
    }

    @discardableResult
    public static func setBrightness(_ value: Float, for displayID: CGDirectDisplayID) -> Bool {
        guard let setBrightness else { return false }
        return setBrightness(displayID, min(1, max(0, value))) == 0
    }

    @discardableResult
    public static func setBrightnessSmooth(_ value: Float, for displayID: CGDirectDisplayID) -> Bool {
        let clamped = min(1, max(0, value))
        if let setBrightnessSmooth {
            return setBrightnessSmooth(displayID, clamped) == 0
        }
        return setBrightness(clamped, for: displayID)
    }

    public static func linearBrightness(for displayID: CGDirectDisplayID) -> Float? {
        guard let getLinearBrightness else { return nil }
        var value: Float = 0
        guard getLinearBrightness(displayID, &value) == 0 else { return nil }
        return value
    }

    @discardableResult
    public static func setLinearBrightness(_ value: Float, for displayID: CGDirectDisplayID) -> Bool {
        guard let setLinearBrightness else { return false }
        return setLinearBrightness(displayID, min(1, max(0, value))) == 0
    }

    public static func canChangeBrightness(_ displayID: CGDirectDisplayID) -> Bool {
        if let canChangeBrightnessSymbol {
            return canChangeBrightnessSymbol(displayID)
        }
        return CGDisplayIsBuiltin(displayID) != 0
    }

    public static func isBuiltInDisplay(_ displayID: CGDirectDisplayID) -> Bool {
        if let isBuiltInDisplaySymbol {
            return isBuiltInDisplaySymbol(displayID)
        }
        return CGDisplayIsBuiltin(displayID) != 0
    }

    public static func hasBrightnessButtons(_ displayID: CGDirectDisplayID) -> Bool {
        if let hasBrightnessButtonsSymbol {
            return hasBrightnessButtonsSymbol(displayID)
        }
        return CGDisplayIsBuiltin(displayID) != 0
    }

    /// nil when the symbol is missing or the display has no ambient light sensor;
    /// true means macOS Auto Brightness will fight manual writes.
    public static func isAutoBrightnessEnabled(_ displayID: CGDirectDisplayID) -> Bool? {
        guard let ambientLightEnabledSymbol else { return nil }
        var enabled: UInt8 = 0
        guard ambientLightEnabledSymbol(displayID, &enabled) == 0 else { return nil }
        return enabled != 0
    }

    /// Observes brightness changes made by macOS itself: the keyboard
    /// brightness keys, Control Center, and System Settings. The callback runs
    /// on a notification thread; callers must hop to their own actor.
    ///
    /// `DisplayServicesRegisterForBrightnessChangeNotifications` takes the
    /// display ID as the observer token and does not pass the new value, so the
    /// callback reads it with `brightness(for:)`.
    public static func observeBrightnessChanges(
        for displayID: CGDirectDisplayID,
        handler: @escaping @Sendable (CGDirectDisplayID) -> Void
    ) {
        observers.lock.lock()
        observers.handlers[displayID] = handler
        let needsRegistration = !observers.registered.contains(displayID)
        observers.lock.unlock()

        guard needsRegistration else { return }
        let registered = registerBrightnessChangeSymbol.map {
            $0(displayID, UInt32(displayID), brightnessChangeTrampoline) == 0
        } ?? false
        guard registered else { return }
        observers.lock.lock()
        observers.registered.insert(displayID)
        observers.lock.unlock()
    }

    public static func stopObservingBrightnessChanges(for displayID: CGDirectDisplayID) {
        observers.lock.lock()
        observers.handlers.removeValue(forKey: displayID)
        let wasRegistered = observers.registered.remove(displayID) != nil
        observers.lock.unlock()

        guard wasRegistered else { return }
        _ = unregisterBrightnessChangeSymbol?(displayID, UInt32(displayID))
    }

    fileprivate static func dispatchBrightnessChange(_ displayID: CGDirectDisplayID) {
        observers.lock.lock()
        let handler = observers.handlers[displayID]
        observers.lock.unlock()
        handler?(displayID)
    }

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
    }
}

private final class BrightnessObserverRegistry: @unchecked Sendable {
    let lock = NSLock()
    var handlers: [CGDirectDisplayID: @Sendable (CGDirectDisplayID) -> Void] = [:]
    var registered: Set<CGDirectDisplayID> = []
}

/// C trampoline. The observer token is the display ID.
private func brightnessChangeTrampoline(
    _ center: UnsafeMutableRawPointer?,
    _ observer: UInt,
    _ name: UnsafeMutableRawPointer?,
    _ object: UnsafeRawPointer?,
    _ info: CFDictionary?
) {
    DisplayServicesAPI.dispatchBrightnessChange(CGDirectDisplayID(truncatingIfNeeded: observer))
}
