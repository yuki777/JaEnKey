import JaEnKeyCore
import Testing

// キーコード（Carbon の Events.h より）
private let leftCommandKey: UInt16 = 55
private let rightCommandKey: UInt16 = 54
private let leftShiftKey: UInt16 = 56

// CGEventFlags の生の値（IOKit の IOLLEvent.h より）
private let capsLockFlag: UInt64 = 0x1_0000
private let shiftFlag: UInt64 = 0x2_0000
private let commandFlag: UInt64 = 0x10_0000
private let leftCommandBit: UInt64 = 0x08
private let rightCommandBit: UInt64 = 0x10

private let leftCommandDown = commandFlag | leftCommandBit
private let rightCommandDown = commandFlag | rightCommandBit
private let noModifiers: UInt64 = 0

struct TapDetectorTests {
    @Test func leftTapSwitches() {
        var detector = TapDetector()
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0) == nil)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.1) == .left)
    }

    @Test func rightTapSwitches() {
        var detector = TapDetector()
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: rightCommandDown, at: 10.0) == nil)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: noModifiers, at: 10.1) == .right)
    }

    @Test func holdJustUnderOneSecondSwitches() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.99) == .left)
    }

    @Test func capsLockOnDoesNotBlockTap() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: rightCommandDown | capsLockFlag, at: 10.0)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: capsLockFlag, at: 10.1) == .right)
    }

    @Test func cleanTapAfterCancelledOneSwitches() {
        var detector = TapDetector()
        // 1 回目: ⌘C のように途中でキーが押されたので無効
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        detector.cancel()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.2)
        // 2 回目: 何も挟まないタップ
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 11.0)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 11.1) == .left)
    }

    @Test func keyPressDuringHoldCancels() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        detector.cancel() // ⌘C の C、クリック、スクロールなど
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.2) == nil)
    }

    @Test func otherModifierDuringHoldCancels() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        _ = detector.flagsChanged(keyCode: leftShiftKey, flags: leftCommandDown | shiftFlag, at: 10.1)
        _ = detector.flagsChanged(keyCode: leftShiftKey, flags: leftCommandDown, at: 10.2)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.3) == nil)
    }

    @Test func commandPressedWhileShiftHeldIsIgnored() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftShiftKey, flags: shiftFlag, at: 10.0)
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: shiftFlag | leftCommandDown, at: 10.1)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: shiftFlag, at: 10.2) == nil)
        #expect(detector.flagsChanged(keyCode: leftShiftKey, flags: noModifiers, at: 10.3) == nil)
    }

    @Test func bothCommandsDoNotSwitch() {
        let bothDown = commandFlag | leftCommandBit | rightCommandBit

        // 後から押した右を先に離す
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: bothDown, at: 10.1)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: leftCommandDown, at: 10.2) == nil)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.3) == nil)

        // 先に押した左を先に離す
        detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: bothDown, at: 10.1)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: rightCommandDown, at: 10.2) == nil)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: noModifiers, at: 10.3) == nil)
    }

    @Test func holdOfExactlyOneSecondDoesNotSwitch() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 11.0) == nil)
    }

    @Test func releaseWithoutPressIsIgnored() {
        var detector = TapDetector()
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.0) == nil)
    }

    @Test func releaseOfSideThatWasNotPressedIsIgnored() {
        var detector = TapDetector()
        // 左の押下だけが記録されている状態で、右の解放が届く（右の押下を取りこぼした場合）
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: noModifiers, at: 10.1) == nil)
    }
}
