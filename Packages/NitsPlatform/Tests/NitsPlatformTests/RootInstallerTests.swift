import Foundation
import NitsCore
import Testing
@testable import NitsPlatform

@Suite("SkyLight mode description decoding")
struct SkyLightModeDescriptionTests {
    private func buffer() -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: CGSModeDescriptionLayout.length)
        bytes.withUnsafeMutableBytes { raw in
            raw.storeBytes(of: UInt32(0x0000_2A2A), toByteOffset: 0, as: UInt32.self)
            raw.storeBytes(of: UInt32(0x0000_0001), toByteOffset: 4, as: UInt32.self)
            raw.storeBytes(of: UInt32(1920), toByteOffset: 8, as: UInt32.self)
            raw.storeBytes(of: UInt32(1080), toByteOffset: 12, as: UInt32.self)
            raw.storeBytes(of: UInt32(32), toByteOffset: 16, as: UInt32.self)
            raw.storeBytes(of: UInt16(60), toByteOffset: 190, as: UInt16.self)
            raw.storeBytes(of: Float(2.0), toByteOffset: 208, as: Float.self)
        }
        return bytes
    }

    @Test("Fields decode at the documented offsets")
    func decode() throws {
        let mode = try #require(SkyLightAPI.decodeModeDescription(buffer()))
        #expect(mode.modeNumber == 0x2A2A)
        #expect(mode.flags == 1)
        #expect(mode.width == 1920)
        #expect(mode.height == 1080)
        #expect(mode.depth == 32)
        #expect(mode.refreshRate == 60)
        #expect(mode.density == 2.0)
        #expect(mode.isHiDPI)
        #expect(mode.pixelWidth == 3840)
        #expect(mode.pixelHeight == 2160)
        #expect(mode.descriptor.isHiDPI)
    }

    @Test("The unusable flag is recognized")
    func unusableFlag() throws {
        var bytes = buffer()
        bytes.withUnsafeMutableBytes { raw in
            raw.storeBytes(of: UInt32(0x4000_0000), toByteOffset: 4, as: UInt32.self)
        }
        let mode = try #require(SkyLightAPI.decodeModeDescription(bytes))
        #expect(!mode.isUsable)
    }

    @Test("Unreasonable descriptions are rejected")
    func rejectsInvalid() {
        var zeroWidth = buffer()
        zeroWidth.withUnsafeMutableBytes { raw in
            raw.storeBytes(of: UInt32(0), toByteOffset: 8, as: UInt32.self)
        }
        #expect(SkyLightAPI.decodeModeDescription(zeroWidth) == nil)
        #expect(SkyLightAPI.decodeModeDescription([UInt8](repeating: 0, count: 10)) == nil)
    }
}

@Suite("Root installer command generation")
struct RootInstallerTests {
    private var samplePlist: Data {
        let plist = OverridePlist(
            vendorID: 0x10AC,
            productID: 0xD066,
            productName: "Test Display",
            scaleResolutions: [
                ScaleResolution(pixelWidth: 3840, pixelHeight: 2160)
            ]
        )
        return (try? plist.encoded()) ?? Data()
    }

    @Test("Install script stages, lints, fixes permissions, and renames")
    func installScript() throws {
        let base64 = OverridePlist.base64(samplePlist)
        let script = try RootInstaller.installScript(
            vendor: 0x10AC,
            product: 0xD066,
            plistBase64: base64
        )
        #expect(script.contains("DisplayVendorID-10ac"))
        #expect(script.contains("DisplayProductID-d066"))
        #expect(script.contains("mktemp '"))
        #expect(script.contains("plutil -lint -s"))
        #expect(script.contains("chmod 644"))
        #expect(script.contains("mv -f"))
        #expect(script.contains(base64))
        #expect(script.hasPrefix("set -eu"))
    }

    @Test("Remove script deletes only the computed path")
    func removeScript() throws {
        let script = try RootInstaller.removeScript(vendor: 0x10AC, product: 0xD066)
        #expect(script.contains("/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-10ac/DisplayProductID-d066"))
        #expect(script.contains("rm -f"))
    }

    @Test("Vendor zero and malformed Base64 are rejected before prompting")
    func rejectsUnsafeInput() {
        #expect(throws: OverridePlistError.invalidVendorID) {
            try RootInstaller.installScript(vendor: 0, product: 1, plistBase64: "AAAA")
        }
        #expect(throws: OverridePlistError.invalidBase64) {
            try RootInstaller.installScript(
                vendor: 1,
                product: 1,
                plistBase64: "not base64!"
            )
        }
    }

    @Test("AppleScript literals escape backslashes before quotes")
    func appleScriptLiteral() {
        let escaped = RootInstaller.appleScriptLiteral("a\"b\\c")
        #expect(escaped == "a\\\"b\\\\c")
    }

    @Test("Production code never accepts a caller-supplied path")
    func generatedPathsOnly() {
        let script = try? RootInstaller.installScript(
            vendor: 0x610,
            product: 0x9C20,
            plistBase64: OverridePlist.base64(samplePlist)
        )
        #expect(script?.contains("DisplayVendorID-610/DisplayProductID-9c20") == true)
    }
}
