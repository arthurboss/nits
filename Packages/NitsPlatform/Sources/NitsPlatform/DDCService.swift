import CoreGraphics
import Foundation
import IOKit
import NitsCore

// Private IOKit symbols, exported from the IOKit framework but not declared in
// the public SDK headers. An IOAVService is a CF object and Create returns +1.
@_silgen_name("IOAVServiceCreateWithService")
private func nitsAVServiceCreateWithService(
    _ allocator: CFAllocator?,
    _ service: io_service_t
) -> Unmanaged<CFTypeRef>?

@_silgen_name("IOAVServiceReadI2C")
private func nitsAVServiceReadI2C(
    _ service: CFTypeRef?,
    _ chipAddress: UInt32,
    _ offset: UInt32,
    _ buffer: UnsafeMutablePointer<UInt8>?,
    _ size: UInt32
) -> IOReturn

@_silgen_name("IOAVServiceWriteI2C")
private func nitsAVServiceWriteI2C(
    _ service: CFTypeRef?,
    _ chipAddress: UInt32,
    _ dataAddress: UInt32,
    _ buffer: UnsafeMutablePointer<UInt8>?,
    _ size: UInt32
) -> IOReturn

/// DDC/CI over the Apple Silicon IOAVService path.
///
/// All IOKit work runs on one serial queue so a wedged monitor cannot stall the
/// main actor or another display. Channels are rebuilt on every topology change
/// and paired with CoreGraphics display IDs by EDID identity, then by traversal
/// order as a last resort.
public final class DDCService: @unchecked Sendable {
    private struct Channel {
        let service: CFTypeRef
        let identity: DDCChannelIdentity?
        let location: String?
    }

    private let queue = DispatchQueue(label: "com.arthurboss.nits.ddc")
    private let suspension = SuspensionGate()
    private var channels: [CGDirectDisplayID: Channel] = [:]
    private var maximums: [CGDirectDisplayID: UInt16] = [:]

    public init() {}

    // MARK: - Quiescing

    /// True while I2C traffic is parked. Callers scheduling writes should skip
    /// rather than treat the no-op as a failed write.
    public var isSuspended: Bool { suspension.isSuspended }

    /// Parks new I2C work and waits, bounded, for the serial queue to run dry.
    /// A wedged monitor cannot block the caller forever.
    public func suspend(timeout: TimeInterval = 1) async {
        suspension.suspend()
        await BlockingCall.run(timeout: timeout, fallback: ()) { [queue] in
            queue.sync {}
        }
    }

    /// Blocking variant for termination paths that cannot await.
    public func suspendBlocking(timeout: TimeInterval = 1) {
        suspension.suspend()
        let drained = DispatchSemaphore(value: 0)
        queue.async { drained.signal() }
        _ = drained.wait(timeout: .now() + timeout)
    }

    public func resume() {
        suspension.resume()
    }

    // MARK: - Public async surface

    @discardableResult
    public func refresh(displayIDs: [CGDirectDisplayID]) async -> Set<CGDirectDisplayID> {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.rebuild(displayIDs: displayIDs))
            }
        }
    }

    public func hasChannel(for displayID: CGDirectDisplayID) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.channels[displayID] != nil)
            }
        }
    }

    public func invalidate() async {
        await withCheckedContinuation { continuation in
            queue.async {
                self.channels.removeAll()
                self.maximums.removeAll()
                continuation.resume()
            }
        }
    }

    public func currentBrightness(for displayID: CGDirectDisplayID) async -> DDCReading? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard !self.suspension.isSuspended,
                      let channel = self.channels[displayID] else {
                    continuation.resume(returning: nil)
                    return
                }
                let reading = self.read(vcp: .brightness, channel: channel)
                if let maximum = reading?.maximum, maximum > 0 {
                    self.maximums[displayID] = maximum
                }
                continuation.resume(returning: reading)
            }
        }
    }

    @discardableResult
    public func setBrightness(level: Double, for displayID: CGDirectDisplayID) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                guard !self.suspension.isSuspended,
                      let channel = self.channels[displayID] else {
                    continuation.resume(returning: false)
                    return
                }
                var maximum = self.maximums[displayID] ?? 0
                if maximum == 0 {
                    maximum = self.read(vcp: .brightness, channel: channel)?.maximum ?? 0
                    if maximum == 0 { maximum = DDCProtocol.fallbackMaximum }
                    self.maximums[displayID] = maximum
                }
                let value = DDCScale.value(level: level, maximum: maximum)
                continuation.resume(returning: self.write(vcp: .brightness, value: value, channel: channel))
            }
        }
    }

    @discardableResult
    public func setPanelPower(_ on: Bool, for displayID: CGDirectDisplayID) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                guard !self.suspension.isSuspended,
                      let channel = self.channels[displayID] else {
                    continuation.resume(returning: false)
                    return
                }
                let value = on ? DDCPanelPowerValue.on.rawValue : DDCPanelPowerValue.off.rawValue
                continuation.resume(returning: self.write(vcp: .panelPower, value: value, channel: channel))
            }
        }
    }

    public func read(_ vcp: DDCVCP, for displayID: CGDirectDisplayID) async -> DDCReading? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard !self.suspension.isSuspended,
                      let channel = self.channels[displayID] else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: self.read(vcp: vcp, channel: channel))
            }
        }
    }

    @discardableResult
    public func write(_ vcp: DDCVCP, value: UInt16, for displayID: CGDirectDisplayID) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                guard !self.suspension.isSuspended,
                      let channel = self.channels[displayID] else {
                    continuation.resume(returning: false)
                    return
                }
                continuation.resume(returning: self.write(vcp: vcp, value: value, channel: channel))
            }
        }
    }

    // MARK: - Queue-confined work

    private func rebuild(displayIDs: [CGDirectDisplayID]) -> Set<CGDirectDisplayID> {
        // Reading EDID is I2C traffic too. Keep the channels already known so
        // routing does not flap while a display transaction is in flight.
        guard !suspension.isSuspended else { return Set(channels.keys) }
        channels.removeAll()
        maximums.removeAll()

        let rawChannels = enumerateChannels()
        let externalIDs = displayIDs.filter { CGDisplayIsBuiltin($0) == 0 }
        guard !externalIDs.isEmpty, !rawChannels.isEmpty else { return [] }

        let displayIdentities = externalIDs.map { displayID in
            DDCChannelIdentity(
                vendor: CGDisplayVendorNumber(displayID),
                model: CGDisplayModelNumber(displayID),
                serial: CGDisplaySerialNumber(displayID),
                serialString: Self.serialString(for: displayID),
                location: Self.channelLocation(for: displayID)
            )
        }
        let matches = DDCChannelMatcher.match(
            channels: rawChannels.map(\.identity),
            displays: displayIdentities
        )
        for (index, displayID) in externalIDs.enumerated() {
            guard let channelIndex = matches[index] else { continue }
            let raw = rawChannels[channelIndex]
            let channel = Channel(
                service: raw.service,
                identity: raw.identity,
                location: raw.location
            )
            // EDID alone proves a cable, not a working DDC path. Probe brightness
            // once so a monitor that never answers falls back to software cleanly.
            guard let probe = read(vcp: .brightness, channel: channel, attempts: 1) else {
                continue
            }
            if probe.maximum > 0 {
                maximums[displayID] = probe.maximum
            }
            channels[displayID] = channel
        }
        return Set(channels.keys)
    }

    private struct RawChannel {
        let service: CFTypeRef
        let identity: DDCChannelIdentity?
        let location: String?
    }

    private func enumerateChannels() -> [RawChannel] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("DCPAVServiceProxy"),
            &iterator
        ) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }

        var result: [RawChannel] = []
        while true {
            let service = IOIteratorNext(iterator)
            guard service != MACH_PORT_NULL else { break }

            if let location = Self.stringProperty(service, "Location"),
               location != "External" {
                IOObjectRelease(service)
                continue
            }
            guard let avService = nitsAVServiceCreateWithService(kCFAllocatorDefault, service)?
                .takeRetainedValue()
            else {
                IOObjectRelease(service)
                continue
            }

            var edid = [UInt8](repeating: 0, count: EDIDParser.blockLength)
            let status = nitsAVServiceReadI2C(
                avService,
                DDCProtocol.edidChipAddress,
                0,
                &edid,
                UInt32(EDIDParser.blockLength)
            )
            let descriptor = status == kIOReturnSuccess ? EDIDParser.parse(edid) : nil
            let identity = descriptor.map {
                DDCChannelIdentity(
                    vendor: $0.vendor,
                    model: $0.model,
                    serial: $0.serial,
                    serialString: $0.serialString,
                    location: nil
                )
            }
            result.append(RawChannel(
                service: avService,
                identity: identity,
                location: Self.stringProperty(service, "Location")
            ))
            IOObjectRelease(service)
        }
        return result
    }

    private func read(
        vcp: DDCVCP,
        channel: Channel,
        attempts: Int = DDCProtocol.Timing.retries
    ) -> DDCReading? {
        for attempt in 0...attempts {
            var request = DDCProtocol.readRequest(vcp: vcp)
            guard send(&request, on: channel) else {
                Self.retryWait(attempt: attempt)
                continue
            }
            usleep(DDCProtocol.Timing.readWaitMicroseconds)

            var reply = [UInt8](repeating: 0, count: DDCProtocol.replyLength)
            let status = nitsAVServiceReadI2C(
                channel.service,
                DDCProtocol.displayChipAddress,
                UInt32(DDCProtocol.displayAddress),
                &reply,
                UInt32(reply.count)
            )
            if status == kIOReturnSuccess {
                switch DDCProtocol.parseReply(reply, expecting: vcp) {
                case let .reading(reading):
                    return reading
                case .unsupported:
                    return nil
                case .invalid:
                    break
                }
            }
            Self.retryWait(attempt: attempt)
        }
        return nil
    }

    private func write(vcp: DDCVCP, value: UInt16, channel: Channel) -> Bool {
        var packet = DDCProtocol.writeRequest(vcp: vcp, value: value)
        for attempt in 0...DDCProtocol.Timing.retries {
            if send(&packet, on: channel) {
                return true
            }
            Self.retryWait(attempt: attempt)
        }
        return false
    }

    /// Every packet goes out twice because some monitors act only on the second
    /// copy.
    private func send(_ buffer: inout [UInt8], on channel: Channel) -> Bool {
        for _ in 0..<DDCProtocol.Timing.writeCycles {
            usleep(DDCProtocol.Timing.writeWaitMicroseconds)
            let status = nitsAVServiceWriteI2C(
                channel.service,
                DDCProtocol.displayChipAddress,
                UInt32(DDCProtocol.displayAddress),
                &buffer,
                UInt32(buffer.count)
            )
            if status != kIOReturnSuccess {
                return false
            }
        }
        return true
    }

    private static func retryWait(attempt: Int) {
        guard attempt < DDCProtocol.Timing.retries else { return }
        usleep(DDCProtocol.Timing.retryWaitMicroseconds)
    }

    // MARK: - IORegistry and CoreDisplay identity

    private static func stringProperty(_ service: io_service_t, _ key: String) -> String? {
        guard let value = IORegistryEntryCreateCFProperty(
            service,
            key as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() else { return nil }
        return value as? String
    }

    private static let coreDisplayInfo:
        (@convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?)? = {
            guard let handle = dlopen(
                "/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay",
                RTLD_LAZY
            ), let symbol = dlsym(handle, "CoreDisplay_DisplayCreateInfoDictionary") else {
                return nil
            }
            return unsafeBitCast(
                symbol,
                to: (@convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?).self
            )
        }()

    private static func displayInfo(_ displayID: CGDirectDisplayID) -> NSDictionary? {
        coreDisplayInfo?(displayID)?.takeRetainedValue() as NSDictionary?
    }

    private static func serialString(for displayID: CGDirectDisplayID) -> String? {
        guard let info = displayInfo(displayID) else { return nil }
        for key in ["kDisplaySerialString", "DisplaySerialString"] {
            if let value = info[key] as? String, !value.isEmpty { return value }
        }
        return nil
    }

    private static func channelLocation(for displayID: CGDirectDisplayID) -> String? {
        guard let info = displayInfo(displayID) else { return nil }
        return info["kIODisplayLocationKey"] as? String ?? info["IODisplayLocation"] as? String
    }
}
