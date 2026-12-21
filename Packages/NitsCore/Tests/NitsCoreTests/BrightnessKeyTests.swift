import Foundation
import Testing
@testable import NitsCore

@Suite("Brightness keys")
struct BrightnessKeyTests {
    private func data1(keyType: Int, phase: Int, repeatKey: Bool = false) -> Int {
        (keyType << 16) | phase | (repeatKey ? 1 : 0)
    }

    @Test("System-defined brightness up key-down decodes")
    func systemDefinedUpDown() {
        let event = BrightnessKeyDecoder.systemDefinedEvent(
            data1: data1(keyType: 2, phase: 0x0A00)
        )
        #expect(event == BrightnessKeyEvent(direction: .up, phase: .keyDown, isRepeat: false))
    }

    @Test("System-defined brightness down key-up decodes")
    func systemDefinedDownUp() {
        let event = BrightnessKeyDecoder.systemDefinedEvent(
            data1: data1(keyType: 3, phase: 0x0B00)
        )
        #expect(event == BrightnessKeyEvent(direction: .down, phase: .keyUp, isRepeat: false))
    }

    @Test("System-defined repeat flag decodes on key-down")
    func systemDefinedRepeat() {
        #expect(
            BrightnessKeyDecoder.systemDefinedEvent(
                data1: data1(keyType: 2, phase: 0x0A00, repeatKey: true)
            )?.isRepeat == true
        )
        #expect(
            BrightnessKeyDecoder.systemDefinedEvent(
                data1: data1(keyType: 3, phase: 0x0B00, repeatKey: true)
            )?.isRepeat == true
        )
    }

    @Test("Other key types and phases are ignored")
    func systemDefinedIgnoresOtherKeys() {
        #expect(BrightnessKeyDecoder.systemDefinedEvent(data1: data1(keyType: 0, phase: 0x0A00)) == nil)
        #expect(BrightnessKeyDecoder.systemDefinedEvent(data1: data1(keyType: 7, phase: 0x0A00)) == nil)
        #expect(BrightnessKeyDecoder.systemDefinedEvent(data1: data1(keyType: 2, phase: 0x0900)) == nil)
        #expect(BrightnessKeyDecoder.systemDefinedEvent(data1: data1(keyType: 3, phase: 0x0C00)) == nil)
    }

    @Test("Media-key subtype is 8")
    func subtype() {
        #expect(BrightnessKeyDecoder.systemDefinedSubtype == 8)
    }

    @Test("Synthetic key codes 144 and 145 decode")
    func keyCodes() {
        #expect(
            BrightnessKeyDecoder.keyDown(keyCode: 144, isRepeat: false)
                == BrightnessKeyEvent(direction: .up, phase: .keyDown, isRepeat: false)
        )
        #expect(
            BrightnessKeyDecoder.keyDown(keyCode: 145, isRepeat: false)
                == BrightnessKeyEvent(direction: .down, phase: .keyDown, isRepeat: false)
        )
        #expect(BrightnessKeyDecoder.keyDown(keyCode: 144, isRepeat: true)?.isRepeat == true)
        #expect(BrightnessKeyDecoder.keyDown(keyCode: 143, isRepeat: false) == nil)
        #expect(BrightnessKeyDecoder.keyDown(keyCode: 146, isRepeat: false) == nil)
    }

    @Test("On-grid values move one 2% step")
    func onGridSteps() {
        #expect(abs(BrightnessKeyStepper.next(from: 0.68, direction: .up) - 0.70) < 1e-9)
        #expect(abs(BrightnessKeyStepper.next(from: 0.68, direction: .down) - 0.66) < 1e-9)
        #expect(abs(BrightnessKeyStepper.next(from: 0.02, direction: .down) - 0.00) < 1e-9)
        #expect(abs(BrightnessKeyStepper.next(from: 1.00, direction: .up) - 1.00) < 1e-9)
    }

    @Test("Off-grid values step from the current position")
    func offGridSteps() {
        #expect(abs(BrightnessKeyStepper.next(from: 0.6875, direction: .up) - 0.70) < 1e-9)
        #expect(abs(BrightnessKeyStepper.next(from: 0.6875, direction: .down) - 0.68) < 1e-9)
        #expect(abs(BrightnessKeyStepper.next(from: 0.9375, direction: .up) - 0.94) < 1e-9)
        #expect(abs(BrightnessKeyStepper.next(from: 0.9375, direction: .down) - 0.92) < 1e-9)
    }

    @Test("Zero and full brightness stay inside the range")
    func clamping() {
        #expect(BrightnessKeyStepper.next(from: 0, direction: .down) == 0)
        #expect(BrightnessKeyStepper.next(from: 0, direction: .up) == BrightnessCurve.combinedStep)
        #expect(BrightnessKeyStepper.next(from: 1, direction: .up) == 1)
        #expect(abs(BrightnessKeyStepper.next(from: 1, direction: .down) - 0.98) < 1e-9)
        #expect(BrightnessKeyStepper.next(from: -1, direction: .up) == BrightnessCurve.combinedStep)
        #expect(BrightnessKeyStepper.next(from: 2, direction: .down) == 0.98)
    }

    @Test("Stepping covers every grid value without duplicates")
    func stepSequence() {
        var value = 0.0
        var seen: [Double] = [value]
        while value < 1 {
            value = BrightnessKeyStepper.next(from: value, direction: .up)
            seen.append(value)
        }
        #expect(seen.count == 51)
        #expect(value == 1)
        for (index, entry) in seen.enumerated() {
            #expect(abs(entry - Double(index) * BrightnessCurve.combinedStep) < 1e-9)
        }

        value = 1
        while value > 0 {
            value = BrightnessKeyStepper.next(from: value, direction: .down)
        }
        #expect(value == 0)
    }

    @Test("Non-finite and non-positive step inputs clamp")
    func nonFinite() {
        #expect(BrightnessKeyStepper.next(from: .nan, direction: .up) == BrightnessCurve.combinedStep)
        #expect(BrightnessKeyStepper.next(from: .infinity, direction: .down) == 0.98)
        #expect(BrightnessKeyStepper.next(from: 0.5, direction: .up, step: 0) == 0.5)
    }
}
