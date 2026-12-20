import Foundation

/// Persistence-safe description of a display panel and the connection it arrived on.
public struct DisplayIdentity: Codable, Hashable, Sendable {
    public var vendor: UInt32
    public var model: UInt32
    public var serial: UInt32
    public var serialString: String?
    public var systemUUID: String?
    public var unitNumber: UInt32
    public var location: String?
    public var name: String
    public var isBuiltin: Bool

    public init(
        vendor: UInt32,
        model: UInt32,
        serial: UInt32,
        serialString: String? = nil,
        systemUUID: String? = nil,
        unitNumber: UInt32,
        location: String? = nil,
        name: String,
        isBuiltin: Bool
    ) {
        self.vendor = vendor
        self.model = model
        self.serial = serial
        self.serialString = serialString
        self.systemUUID = systemUUID
        self.unitNumber = unitNumber
        self.location = location
        self.name = name
        self.isBuiltin = isBuiltin
    }

    /// Key used to store settings across reconnects.
    ///
    /// Apple Silicon can hand out a different system UUID to identical panels
    /// depending on which display engine they attach to, so a stable panel
    /// identifier wins: the manufacturer serial, or the EDID UUID when the panel
    /// exposes no serial. The system UUID is the next best fallback; the
    /// connection location is the last resort.
    public var persistenceKey: String {
        if let serial = normalizedSerialString {
            return "serial:\(vendorHex):\(modelHex):\(serial)"
        }
        if let uuid = systemUUID?.trimmingCharacters(in: .whitespacesAndNewlines), !uuid.isEmpty {
            return "uuid:\(uuid)"
        }
        let connection = location?.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffix = (connection?.isEmpty == false ? connection! : "unit\(unitNumber)")
        return "conn:\(vendorHex):\(modelHex):\(serialHex):\(suffix)"
    }

    private var normalizedSerialString: String? {
        guard let value = serialString?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty,
              value != "0"
        else { return nil }
        return value.uppercased()
    }

    private var vendorHex: String { String(vendor, radix: 16) }
    private var modelHex: String { String(model, radix: 16) }
    private var serialHex: String { String(serial, radix: 16) }
}
