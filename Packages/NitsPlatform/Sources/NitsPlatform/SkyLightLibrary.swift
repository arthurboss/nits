import Darwin
import Foundation

/// Resolves private SkyLight symbols at runtime. Every caller must degrade
/// gracefully when a symbol disappears in a future macOS release.
enum SkyLightLibrary {
    nonisolated(unsafe) static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
        RTLD_LAZY
    )

    /// Resolves the first available name. CoreGraphics re-exports the `CGS*`
    /// aliases of SkyLight's `SLS*` symbols, so try both spellings and the
    /// process-wide scope.
    static func function<T>(_ names: [String]) -> T? {
        var handles: [UnsafeMutableRawPointer?] = []
        if let handle {
            handles.append(handle)
        }
        // RTLD_DEFAULT is (void *)-2.
        handles.append(UnsafeMutableRawPointer(bitPattern: -2))

        for handle in handles {
            guard let handle else { continue }
            for name in names {
                if let symbol = dlsym(handle, name) {
                    return unsafeBitCast(symbol, to: T.self)
                }
            }
        }
        return nil
    }
}
