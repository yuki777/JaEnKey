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
private let bothCommandsDown = commandFlag | leftCommandBit | rightCommandBit
private let noModifiers: UInt64 = 0

/// タップにならなかった理由。`miss` でなければ nil。
private func missReason(_ outcome: TapDetector.Outcome?) -> TapDetector.MissReason? {
    if case .miss(_, _, let reason) = outcome {
        return reason
    }
    return nil
}

struct TapDetectorTests {
    @Test func leftTapSwitches() {
        var detector = TapDetector()
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0) == nil)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.1) == .tap(.left))
    }

    @Test func rightTapSwitches() {
        var detector = TapDetector()
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: rightCommandDown, at: 10.0) == nil)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: noModifiers, at: 10.1) == .tap(.right))
    }

    @Test func holdJustUnderOneSecondSwitches() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.99) == .tap(.left))
    }

    @Test func capsLockOnDoesNotBlockTap() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: rightCommandDown | capsLockFlag, at: 10.0)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: capsLockFlag, at: 10.1) == .tap(.right))
    }

    @Test func cleanTapAfterCancelledOneSwitches() {
        var detector = TapDetector()
        // 1 回目: ⌘C のように途中でキーが押されたので無効
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        detector.cancel()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.2)
        // 2 回目: 何も挟まないタップ
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 11.0)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 11.1) == .tap(.left))
    }

    @Test func keyPressDuringHoldCancels() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        detector.cancel() // ⌘C の C、クリック、スクロールなど
        #expect(missReason(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.2)) == .otherInput)
    }

    // ⌘を押している間にキーが押された場合。⌘とキーのどちらが先に離されたかを見分ける。
    // 時刻は、引き算の結果が 2 進数で正確に表せる値にしている。

    private let someKey: UInt16 = 40
    private let anotherKey: UInt16 = 0

    @Test func commandReleasedBeforeTheKeyIsRollover() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: rightCommandDown, at: 10.0)
        detector.keyDown(keyCode: someKey, at: 10.25)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: noModifiers, at: 10.5)
            == .rollover(.right, held: 0.5, overlap: 0.25))
    }

    @Test func keyReleasedBeforeCommandIsAnOrdinaryShortcut() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        detector.keyDown(keyCode: someKey, at: 10.25)
        detector.keyUp(keyCode: someKey)
        #expect(missReason(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.5)) == .key)
    }

    @Test func secondKeyDownDuringHoldIsNotRollover() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        detector.keyDown(keyCode: someKey, at: 10.25)
        detector.keyDown(keyCode: anotherKey, at: 10.5)
        #expect(missReason(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.75)) == .key)
    }

    @Test func holdingSinceEndsAtTheFirstKeyDown() {
        var detector = TapDetector()
        #expect(detector.holdingSince == nil)
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        #expect(detector.holdingSince == 10.0)
        detector.keyDown(keyCode: someKey, at: 10.25)
        #expect(detector.holdingSince == nil)
    }

    @Test func releaseOfKeyPressedBeforeCommandDoesNotBlockTap() {
        var detector = TapDetector()
        // 前の文字のキーを離しきる前に⌘をタップした場合
        detector.keyDown(keyCode: anotherKey, at: 9.75)
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        detector.keyUp(keyCode: anotherKey)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.25) == .tap(.left))
    }

    @Test func releaseOfKeyPressedBeforeCommandDoesNotEndRollover() {
        var detector = TapDetector()
        detector.keyDown(keyCode: anotherKey, at: 9.75)
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: rightCommandDown, at: 10.0)
        detector.keyDown(keyCode: someKey, at: 10.25)
        detector.keyUp(keyCode: anotherKey)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: noModifiers, at: 10.5)
            == .rollover(.right, held: 0.5, overlap: 0.25))
    }

    @Test func clickAfterKeyDownDuringHoldIsNotRollover() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        detector.keyDown(keyCode: someKey, at: 10.25)
        detector.cancel()
        #expect(missReason(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.5)) == .otherInput)
    }

    @Test func rolloverHeldForOneSecondIsIgnored() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        detector.keyDown(keyCode: someKey, at: 10.75)
        #expect(missReason(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 11.0)) == .key)
    }

    @Test func otherModifierDuringHoldCancels() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        _ = detector.flagsChanged(keyCode: leftShiftKey, flags: leftCommandDown | shiftFlag, at: 10.1)
        _ = detector.flagsChanged(keyCode: leftShiftKey, flags: leftCommandDown, at: 10.2)
        #expect(missReason(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.3)) == .otherModifier)
    }

    @Test func commandPressedWhileShiftHeldIsIgnored() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftShiftKey, flags: shiftFlag, at: 10.0)
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: shiftFlag | leftCommandDown, at: 10.1)
        #expect(missReason(detector.flagsChanged(keyCode: leftCommandKey, flags: shiftFlag, at: 10.2)) == .otherModifier)
        #expect(detector.flagsChanged(keyCode: leftShiftKey, flags: noModifiers, at: 10.3) == nil)
    }

    // 急いで「左→右」と押すと、左を離しきる前に右を押すことがある。
    // そのときは後から押した側（最後に意図した側）で切り替える。

    @Test func laterPressedRightSwitchesWhenLeftIsReleasedFirst() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.000)
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: bothCommandsDown, at: 10.085)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: rightCommandDown, at: 10.108) == nil)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: noModifiers, at: 10.223) == .tap(.right))
    }

    @Test func laterPressedLeftSwitchesWhenRightIsReleasedFirst() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: rightCommandDown, at: 10.000)
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: bothCommandsDown, at: 10.103)
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: leftCommandDown, at: 10.141) == nil)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.257) == .tap(.left))
    }

    @Test func commandTappedWhileTheOtherIsHeldSwitchesOnce() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: bothCommandsDown, at: 10.1)
        // 後から押した右を先に離す。左はまだ押されている
        #expect(detector.flagsChanged(keyCode: rightCommandKey, flags: leftCommandDown, at: 10.2) == .tap(.right))
        // 先に押していた左は、途中で右が押されたので単独タップではない
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 10.3) == nil)
    }

    @Test func keyPressWhileBothCommandsAreHeldCancels() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        _ = detector.flagsChanged(keyCode: rightCommandKey, flags: bothCommandsDown, at: 10.1)
        detector.cancel()
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: rightCommandDown, at: 10.2) == nil)
        #expect(missReason(detector.flagsChanged(keyCode: rightCommandKey, flags: noModifiers, at: 10.3)) == .otherInput)
    }

    @Test func holdOfExactlyOneSecondDoesNotSwitch() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 11.0) 
            == .miss(.left, held: 1.0, reason: .heldTooLong))
    }

    @Test func firstReasonIsKeptWhenSeveralThingsRuleOutTheTap() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        _ = detector.flagsChanged(keyCode: leftShiftKey, flags: leftCommandDown | shiftFlag, at: 10.25)
        detector.keyDown(keyCode: 40, at: 10.5) // ⌘⇧+キー
        detector.cancel()
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: shiftFlag, at: 10.75)
            == .miss(.left, held: 0.75, reason: .otherModifier))
    }

    @Test func tapAfterMissSwitches() {
        var detector = TapDetector()
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 10.0)
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 11.5) // 押し続けたので無効
        _ = detector.flagsChanged(keyCode: leftCommandKey, flags: leftCommandDown, at: 12.0)
        #expect(detector.flagsChanged(keyCode: leftCommandKey, flags: noModifiers, at: 12.25) == .tap(.left))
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
