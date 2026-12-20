import Foundation
import Testing
@testable import NitsCore

@Suite("Override plist")
struct OverridePlistTests {
    @Test("8, 12, and 16 byte forms use big-endian pixels")
    func encodings() throws {
        let compact = ScaleResolution(pixelWidth: 3840, pixelHeight: 2160, format: .compact8)
        #expect(try compact.encoded() == Data([0x00, 0x00, 0x0F, 0x00, 0x00, 0x00, 0x08, 0x70]))

        let standard = ScaleResolution(pixelWidth: 3840, pixelHeight: 2160, format: .standard12)
        #expect(
            try standard.encoded()
                == Data([
                    0x00, 0x00, 0x0F, 0x00,
                    0x00, 0x00, 0x08, 0x70,
                    0x00, 0x00, 0x00, 0x01
                ])
        )

        let extended = ScaleResolution(pixelWidth: 3840, pixelHeight: 2160, format: .extended16)
        #expect(
            try extended.encoded()
                == Data([
                    0x00, 0x00, 0x0F, 0x00,
                    0x00, 0x00, 0x08, 0x70,
                    0x00, 0x00, 0x00, 0x09,
                    0x00, 0xA0, 0x00, 0x00
                ])
        )
    }

    @Test("Decoding round-trips every format")
    func decodingRoundTrip() throws {
        for format in ScaleResolutionFormat.allCases {
            let original = ScaleResolution(pixelWidth: 3024, pixelHeight: 1964, format: format)
            let decoded = try ScaleResolution.decode(try original.encoded())
            #expect(decoded == original)
        }
    }

    @Test("Unsupported entry lengths are rejected")
    func unsupportedLength() {
        #expect(throws: OverridePlistError.invalidScaleResolutionLength(10)) {
            try ScaleResolution.decode(Data(repeating: 0, count: 10))
        }
    }

    @Test("Zero-sized entries are rejected")
    func zeroSize() {
        var bytes = Data()
        bytes.append(contentsOf: [UInt8](repeating: 0, count: 8))
        #expect(throws: OverridePlistError.self) {
            try ScaleResolution.decode(bytes)
        }
    }

    @Test("Generated property lists parse back with metadata and marker")
    func generatedPlistParses() throws {
        let plist = OverridePlist(
            vendorID: 0x10AC,
            productID: 0xD066,
            productName: "Studio Display",
            scaleResolutions: [
                ScaleResolution(pixelWidth: 3840, pixelHeight: 2160),
                ScaleResolution(pixelWidth: 2880, pixelHeight: 1620, format: .extended16)
            ]
        )
        let data = try plist.encoded()
        #expect(OverridePlist.containsNitsMarker(data))

        let parsed = try OverridePlist.parse(data)
        #expect(parsed.vendorID == 0x10AC)
        #expect(parsed.productID == 0xD066)
        #expect(parsed.productName == "Studio Display")
        #expect(parsed.ioGFlags == 4)
        #expect(parsed.managedByNits)
        #expect(parsed.scaleResolutions == plist.scaleResolutions)
    }

    @Test("Merging preserves unrelated keys and replaces scale resolutions")
    func mergePreservesForeignKeys() throws {
        let existing: [String: Any] = [
            "DisplayProductName": "Old Name",
            "SomeVendorKey": "keep me",
            "scale-resolutions": [Data(count: 8)]
        ]
        let existingData = try PropertyListSerialization.data(
            fromPropertyList: existing,
            format: .binary,
            options: 0
        )
        let plist = OverridePlist(
            vendorID: 0x1234,
            productID: 0x5678,
            scaleResolutions: [ScaleResolution(pixelWidth: 1920, pixelHeight: 1080)]
        )
        let merged = try plist.encoded(mergingInto: existingData)
        let dictionary = try #require(
            try PropertyListSerialization.propertyList(from: merged, options: [], format: nil)
                as? [String: Any]
        )
        #expect(dictionary["SomeVendorKey"] as? String == "keep me")
        #expect(dictionary["DisplayProductName"] as? String == "Old Name")
        #expect((dictionary["scale-resolutions"] as? [Data])?.count == 1)
        #expect((dictionary[OverridePlist.nitsMarkerKey] as? NSNumber)?.boolValue == true)
    }

    @Test("A foreign file without the marker is not reported as managed")
    func foreignMarker() throws {
        let entry = try ScaleResolution(pixelWidth: 1920, pixelHeight: 1080).encoded()
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["scale-resolutions": [entry]],
            format: .xml,
            options: 0
        )
        #expect(!OverridePlist.containsNitsMarker(data))
        #expect(try OverridePlist.parse(data).managedByNits == false)
    }

    @Test("Parsing rejects non-dictionary and malformed documents")
    func parseRejectsMalformed() throws {
        let array = try PropertyListSerialization.data(
            fromPropertyList: [1, 2, 3],
            format: .xml,
            options: 0
        )
        #expect(throws: OverridePlistError.invalidPlistRoot) {
            try OverridePlist.parse(array)
        }

        let missing = try PropertyListSerialization.data(
            fromPropertyList: ["DisplayVendorID": 1],
            format: .xml,
            options: 0
        )
        #expect(throws: OverridePlistError.missingScaleResolutions) {
            try OverridePlist.parse(missing)
        }

        let wrongType = try PropertyListSerialization.data(
            fromPropertyList: ["scale-resolutions": ["not data"]],
            format: .xml,
            options: 0
        )
        #expect(throws: OverridePlistError.invalidScaleResolutionType) {
            try OverridePlist.parse(wrongType)
        }
    }

    @Test("Entry count is bounded")
    func entryCountBound() {
        let tooMany = (0..<(OverridePlistLimits.maximumEntries + 1)).map { _ in
            ScaleResolution(pixelWidth: 1920, pixelHeight: 1080)
        }
        let plist = OverridePlist(vendorID: 1, productID: 2, scaleResolutions: tooMany)
        #expect(throws: OverridePlistError.tooManyEntries(tooMany.count)) {
            try plist.validated()
        }
    }

    @Test("Display names with control characters are rejected")
    func nameValidation() {
        let plist = OverridePlist(
            vendorID: 1,
            productID: 2,
            productName: "Bad\nName",
            scaleResolutions: [ScaleResolution(pixelWidth: 1920, pixelHeight: 1080)]
        )
        #expect(throws: OverridePlistError.self) {
            try plist.validated()
        }
    }

    @Test("Base64 helpers reject garbage and round-trip bytes")
    func base64() throws {
        let data = Data([0, 1, 2, 3, 4, 5])
        let encoded = OverridePlist.base64(data)
        #expect(try OverridePlist.data(base64: encoded) == data)
        #expect(throws: OverridePlistError.invalidBase64) {
            try OverridePlist.data(base64: "not base64!")
        }
        #expect(throws: OverridePlistError.invalidBase64) {
            try OverridePlist.data(base64: "")
        }
    }

    @Test("Override paths use unpadded lowercase hex")
    func paths() {
        #expect(OverrideLocation.vendorDirectoryName(0x10AC) == "DisplayVendorID-10ac")
        #expect(OverrideLocation.productFileName(0x0) == "DisplayProductID-0")
        #expect(
            OverrideLocation.filePath(vendor: 0x610, product: 0x9C20)
                == "/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-610/DisplayProductID-9c20"
        )
        #expect(OverrideLocation.parseVendorDirectoryName("DisplayVendorID-10ac") == 0x10AC)
        #expect(OverrideLocation.parseProductFileName("DisplayProductID-0") == 0)
        #expect(OverrideLocation.parseVendorDirectoryName("DisplayVendorID-") == nil)
        #expect(OverrideLocation.parseVendorDirectoryName("DisplayVendorID-xyz") == nil)
        #expect(OverrideLocation.parseProductFileName("DisplayProductID-/tmp") == nil)
    }

    @Test("Vendor zero is rejected")
    func vendorZero() {
        #expect(throws: OverridePlistError.invalidVendorID) {
            try OverrideLocation.validate(vendor: 0)
        }
    }
}
