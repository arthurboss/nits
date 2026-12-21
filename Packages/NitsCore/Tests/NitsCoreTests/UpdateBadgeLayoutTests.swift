import CoreGraphics
import Testing
@testable import NitsCore

@Suite("Update badge layout")
struct UpdateBadgeLayoutTests {
    @Test("Canvas matches the symbol so the icon does not shift")
    func canvasMatchesSymbol() {
        let layout = UpdateBadgeLayout(symbolSize: CGSize(width: 18, height: 16))
        #expect(layout.canvasSize == CGSize(width: 18, height: 16))
        #expect(layout.symbolSize == CGSize(width: 18, height: 16))
        #expect(layout.symbolOrigin == .zero)
    }

    @Test("Dot stays fully inside the top-right corner")
    func dotInsideTopRightCorner() {
        let layout = UpdateBadgeLayout(symbolSize: CGSize(width: 18, height: 16))
        #expect(layout.dotRect.width > 0)
        #expect(layout.dotRect.minX >= 0)
        #expect(layout.dotRect.minY >= 0)
        #expect(layout.dotRect.maxX <= layout.canvasSize.width)
        #expect(layout.dotRect.maxY <= layout.canvasSize.height)
        #expect(layout.dotRect.midX > layout.canvasSize.width / 2)
        #expect(layout.dotRect.midY > layout.canvasSize.height / 2)
        #expect(layout.dotGap > 0)
    }

    @Test("Dot diameter follows the symbol height")
    func dotScalesWithSymbolHeight() {
        let small = UpdateBadgeLayout(symbolSize: CGSize(width: 18, height: 20))
        let large = UpdateBadgeLayout(symbolSize: CGSize(width: 27, height: 30))
        #expect(abs(small.dotRect.width - 6) < 0.000_001)
        #expect(abs(large.dotRect.width - 9) < 0.000_001)
    }

    @Test("Tiny symbols clamp the dot instead of clipping it")
    func tinySymbolClampsDot() {
        let layout = UpdateBadgeLayout(symbolSize: CGSize(width: 3, height: 3))
        #expect(layout.dotRect.width == 2)
        #expect(layout.dotRect.minX >= 0)
        #expect(layout.dotRect.minY >= 0)
        #expect(layout.dotRect.maxX <= 3)
        #expect(layout.dotRect.maxY <= 3)
    }

    @Test("Zero-sized symbols produce no dot")
    func zeroSymbolProducesNoDot() {
        let layout = UpdateBadgeLayout(symbolSize: .zero)
        #expect(layout.dotRect.width == 0)
        #expect(layout.dotGap == 0)
    }
}
