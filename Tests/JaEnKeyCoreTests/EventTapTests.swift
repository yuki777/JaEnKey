import CoreGraphics
import Testing

@testable import JaEnKeyCore

/// 実物の CGEvent を渡して、イベントの読み取りから判定までを通しで確かめる。
@MainActor
struct EventTapTests {
    private let leftCommandKey: CGKeyCode = 55
    private let leftCommandDown: UInt64 = 0x10_0000 | 0x08

    private func modifierEvent(keyCode: CGKeyCode, flags: UInt64) -> CGEvent {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true)!
        event.type = .flagsChanged
        event.flags = CGEventFlags(rawValue: flags)
        return event
    }

    private func keyDownEvent(keyCode: CGKeyCode) -> CGEvent {
        CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true)!
    }

    private func keyUpEvent(keyCode: CGKeyCode) -> CGEvent {
        CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false)!
    }

    @Test func leftCommandTapIsReported() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap { taps.append($0) }

        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps == [.left])
    }

    @Test func keyPressDuringHoldSuppressesTap() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap { taps.append($0) }

        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .keyDown, event: keyDownEvent(keyCode: 8)) // ⌘C の C
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps.isEmpty)
    }

    @Test func ordinaryShortcutDoesNotSwitch() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap(rolloverPolicy: .switchInput) { taps.append($0) }

        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .keyDown, event: keyDownEvent(keyCode: 8))
        tap.handle(type: .keyUp, event: keyUpEvent(keyCode: 8)) // C を先に離す
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps.isEmpty)
    }

    // ⌘を離しきる前に次のキーを押し、そのキーより先に⌘を離した場合（issue #6）

    @Test func commandReleasedBeforeTheKeyDoesNotSwitchByDefault() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap { taps.append($0) }

        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .keyDown, event: keyDownEvent(keyCode: 8))
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))
        tap.handle(type: .keyUp, event: keyUpEvent(keyCode: 8))

        #expect(taps.isEmpty)
    }

    @Test func commandReleasedBeforeTheKeySwitchesWhenPolicyIsSwitch() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap(rolloverPolicy: .switchInput) { taps.append($0) }

        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .keyDown, event: keyDownEvent(keyCode: 8))
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))
        tap.handle(type: .keyUp, event: keyUpEvent(keyCode: 8))

        #expect(taps == [.left])
    }

    @Test func repeatOfKeyHeldSinceBeforeCommandIsNotRollover() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap(rolloverPolicy: .switchInput) { taps.append($0) }

        // ⌘より前から押し続けているキーの繰り返しが、⌘を押している間に 1 つだけ届く場合
        tap.handle(type: .keyDown, event: keyDownEvent(keyCode: 8))
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        let keyRepeat = keyDownEvent(keyCode: 8)
        keyRepeat.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        tap.handle(type: .keyDown, event: keyRepeat)
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))
        tap.handle(type: .keyUp, event: keyUpEvent(keyCode: 8))

        #expect(taps.isEmpty)
    }

    @Test func changedPolicyAppliesToTheNextRelease() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap { taps.append($0) }

        // メニューで切り替えた場合。起動し直さなくても反映される
        tap.rolloverPolicy = .switchInput
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .keyDown, event: keyDownEvent(keyCode: 8))
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps == [.left])
    }

    @Test func releaseOfKeyPressedBeforeCommandDoesNotSuppressTap() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap { taps.append($0) }

        // 前の文字のキーを離しきる前に⌘をタップした場合。キーを離すイベントは「他の入力」に数えない
        tap.handle(type: .keyDown, event: keyDownEvent(keyCode: 8))
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .keyUp, event: keyUpEvent(keyCode: 8))
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps == [.left])
    }

    private func scrollEvent(momentumPhase: Int64) -> CGEvent {
        let event = CGEvent(
            scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -10, wheel2: 0, wheel3: 0)!
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentumPhase)
        return event
    }

    @Test func scrollingByHandDuringHoldSuppressesTap() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap { taps.append($0) }

        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .scrollWheel, event: scrollEvent(momentumPhase: 0)) // ⌘+スクロール
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps.isEmpty)
    }

    @Test func momentumScrollDoesNotSuppressTap() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap { taps.append($0) }

        // トラックパッドを弾いて指を離したあと、慣性で流れ続けているスクロール
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .scrollWheel, event: scrollEvent(momentumPhase: 2))
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps == [.left])
    }

    @Test func ownEisuKanaEventsDoNotSuppressTap() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap { taps.append($0) }

        // 直前のタップで送った英数キーのイベントが、次の⌘を押している最中に届く場合
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        for event in KeySender.makeEvents(for: .eisu) {
            tap.handle(type: event.type, event: event)
        }
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps == [.left])
    }

    @Test func tapDisabledNotificationDiscardsHalfFinishedTap() {
        var taps: [TapDetector.Side] = []
        let tap = EventTap { taps.append($0) }

        // 押下のあとにタップが止められた場合、その間の入力を見逃しているので成立させない
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        tap.handle(type: .tapDisabledByTimeout, event: keyDownEvent(keyCode: 0))
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps.isEmpty)
    }
}
