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
}
