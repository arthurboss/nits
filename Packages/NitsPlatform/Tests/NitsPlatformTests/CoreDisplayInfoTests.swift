import Foundation
import Testing
@testable import NitsPlatform

@Suite("CoreDisplay info")
struct CoreDisplayInfoTests {
    @Test("Serial string keys")
    func serialStringKeys() {
        #expect(CoreDisplayInfo.serialString(from: ["kDisplaySerialString": " ABC123 "]) == "ABC123")
        #expect(CoreDisplayInfo.serialString(from: ["DisplaySerialString": "DEF456"]) == "DEF456")
        #expect(CoreDisplayInfo.serialString(from: ["AlphanumericSerialNumber": "GHI789"]) == "GHI789")
        #expect(CoreDisplayInfo.serialString(from: ["DisplayProductSerialNumber": "JKL012"]) == "JKL012")
    }

    @Test("Preferred serial key wins")
    func serialStringPrecedence() {
        let info: NSDictionary = [
            "DisplaySerialString": "SECOND",
            "kDisplaySerialString": "FIRST",
        ]
        #expect(CoreDisplayInfo.serialString(from: info) == "FIRST")
    }

    @Test("Blank and placeholder serials are ignored")
    func serialStringPlaceholders() {
        #expect(CoreDisplayInfo.serialString(from: ["kDisplaySerialString": "   "]) == nil)
        #expect(CoreDisplayInfo.serialString(from: ["kDisplaySerialString": "0"]) == nil)
        #expect(
            CoreDisplayInfo.serialString(from: [
                "kDisplaySerialString": "0",
                "DisplaySerialString": "REAL",
            ]) == "REAL"
        )
    }

    @Test("Location keys")
    func locationKeys() {
        #expect(CoreDisplayInfo.location(from: ["IODisplayLocation": "a/b"]) == "a/b")
        #expect(CoreDisplayInfo.location(from: ["kIODisplayLocationKey": "c/d"]) == "c/d")
        #expect(CoreDisplayInfo.location(from: ["IODisplayLocation": "  "]) == nil)
    }

    @Test("The virtual device flag is read from the info dictionary")
    func virtualDeviceFlag() {
        #expect(CoreDisplayInfo.isVirtualDevice(from: ["kCGDisplayIsVirtualDevice": 1]))
        #expect(CoreDisplayInfo.isVirtualDevice(from: ["DisplayIsVirtualDevice": true]))
        #expect(!CoreDisplayInfo.isVirtualDevice(from: ["kCGDisplayIsVirtualDevice": 0]))
        #expect(!CoreDisplayInfo.isVirtualDevice(from: [:]))
    }

    @Test("The AirPlay flag is read from the info dictionary")
    func airPlayFlag() {
        #expect(CoreDisplayInfo.isAirPlay(from: ["kCGDisplayIsAirPlay": 1]))
        #expect(!CoreDisplayInfo.isAirPlay(from: ["kCGDisplayIsAirPlay": 0]))
        #expect(!CoreDisplayInfo.isAirPlay(from: [:]))
    }

    @Test("Only a real external display engine counts as external transport")
    func externalTransport() {
        let external = [
            "IODisplayLocation": "IOService:/AppleARMPE/arm-io@10F00000/AppleH16GFamilyIO/dispext0@A0000000/IOMobileFramebufferShim",
        ] as NSDictionary
        let builtIn = [
            "IODisplayLocation": "IOService:/AppleARMPE/arm-io@10F00000/AppleH16GFamilyIO/disp0@0/IOMobileFramebufferShim",
            "CGDisplayCADeviceName": "primary",
        ] as NSDictionary
        let caDeviceNamed = ["CGDisplayCADeviceName": "external-0"] as NSDictionary

        #expect(CoreDisplayInfo.hasExternalTransport(from: external))
        #expect(!CoreDisplayInfo.hasExternalTransport(from: builtIn))
        #expect(CoreDisplayInfo.hasExternalTransport(from: caDeviceNamed))
        #expect(!CoreDisplayInfo.hasExternalTransport(from: [:]))
    }
}
