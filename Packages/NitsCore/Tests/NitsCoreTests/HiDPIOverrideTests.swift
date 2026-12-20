import Testing
@testable import NitsCore

@Suite("HiDPI override planning")
struct HiDPIOverrideTests {
    @Test("The standard ladder starts native and keeps the aspect ratio")
    func standardLadder() {
        let sizes = HiDPIOverride.standardLogicalSizes(nativeWidth: 1920, nativeHeight: 1080)
        #expect(sizes.first == LogicalResolution(width: 1920, height: 1080))
        #expect(sizes.contains(LogicalResolution(width: 1440, height: 810)))
        #expect(sizes.contains(LogicalResolution(width: 1200, height: 674)))
        // 50% of this panel would be 540 points high, below the minimum.
        #expect(!sizes.contains(LogicalResolution(width: 960, height: 540)))
        #expect(Set(sizes).count == sizes.count)

        for size in sizes {
            let aspect = Double(size.width) / Double(size.height)
            #expect(abs(aspect - 16.0 / 9.0) < 0.01)
        }
    }

    @Test("Tiny sizes are skipped")
    func tinySizesSkipped() {
        let sizes = HiDPIOverride.standardLogicalSizes(nativeWidth: 1024, nativeHeight: 768)
        #expect(sizes.allSatisfy { $0.width >= 800 && $0.height >= 600 })
        #expect(sizes.first == LogicalResolution(width: 1024, height: 768))
    }

    @Test("Invalid native sizes produce no ladder")
    func invalidNative() {
        #expect(HiDPIOverride.standardLogicalSizes(nativeWidth: 0, nativeHeight: 1080).isEmpty)
        #expect(HiDPIOverride.standardLogicalSizes(nativeWidth: 1920, nativeHeight: -1).isEmpty)
    }

    @Test("Native logical size prefers the HiDPI mode at full backing")
    func nativeLogicalSize() {
        func mode(_ width: Int, _ height: Int, _ pixelWidth: Int, _ pixelHeight: Int) -> ModeDescriptor {
            ModeDescriptor(ioDisplayModeID: 1, width: width, height: height,
                           pixelWidth: pixelWidth, pixelHeight: pixelHeight, refreshRate: 60)
        }
        // A 4K panel with both 1x and HiDPI modes yields 1920 × 1080.
        #expect(
            HiDPIOverride.nativeLogicalSize(from: [
                mode(3840, 2160, 3840, 2160),
                mode(1920, 1080, 3840, 2160)
            ]) == LogicalResolution(width: 1920, height: 1080)
        )
        // A 1080p panel has no HiDPI mode; the 2x logical size is half.
        #expect(
            HiDPIOverride.nativeLogicalSize(from: [mode(1920, 1080, 1920, 1080)])
                == LogicalResolution(width: 960, height: 540)
        )
        // The built-in panel only reports its HiDPI mode.
        #expect(
            HiDPIOverride.nativeLogicalSize(from: [mode(1512, 982, 3024, 1964)])
                == LogicalResolution(width: 1512, height: 982)
        )
        #expect(HiDPIOverride.nativeLogicalSize(from: []) == nil)
    }

    @Test("The native size is kept even below the small-step minimum")
    func nativeBelowMinimumKept() {
        let sizes = HiDPIOverride.standardLogicalSizes(nativeWidth: 960, nativeHeight: 540)
        #expect(sizes == [LogicalResolution(width: 960, height: 540)])
    }

    @Test("Entries are the 2x backing sizes and preserve the chosen format")
    func entriesUseBackingPixels() throws {
        let sizes = [
            LogicalResolution(width: 1920, height: 1080),
            LogicalResolution(width: 1440, height: 810)
        ]
        let entries = try HiDPIOverride.entries(for: sizes, format: .extended16)
        #expect(entries.count == 2)
        #expect(entries[0].pixelWidth == 3840)
        #expect(entries[0].pixelHeight == 2160)
        #expect(entries[0].format == .extended16)
        #expect(entries[0].flags == 9)
        #expect(entries[0].attributes == 0x00A0_0000)
    }

    @Test("Resolutions beyond the supported dimension fail")
    func oversizedEntryRejected() {
        let sizes = [LogicalResolution(width: 40_000, height: 20_000)]
        #expect(throws: OverridePlistError.self) {
            try HiDPIOverride.entries(for: sizes)
        }
    }

    @Test("A plan produces a parseable override with metadata")
    func planPlist() throws {
        let plan = HiDPIOverridePlan.standard(
            vendor: 0x10AC,
            product: 0xD066,
            productName: "Studio Display",
            nativeWidth: 1920,
            nativeHeight: 1080
        )
        let data = try plan.plistData()
        let parsed = try OverridePlist.parse(data)
        #expect(parsed.vendorID == 0x10AC)
        #expect(parsed.productID == 0xD066)
        #expect(parsed.productName == "Studio Display")
        #expect(parsed.scaleResolutions.count == plan.logicalSizes.count)
        for (logical, entry) in zip(plan.logicalSizes, parsed.scaleResolutions) {
            #expect(entry.pixelWidth == logical.width * 2)
            #expect(entry.pixelHeight == logical.height * 2)
        }
    }
}
