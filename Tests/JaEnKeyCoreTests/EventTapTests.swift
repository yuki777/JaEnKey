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

    @Test func keyPressThatNeverReachedTheTapSuppressesTap() {
        var keyDowns: UInt32 = 100
        var taps: [TapDetector.Side] = []
        let tap = EventTap(keyDownCount: { keyDowns }) { taps.append($0) }

        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: leftCommandDown))
        keyDowns += 1 // 他のアプリが横取りして、このタップには届かなかったキー押下
        tap.handle(type: .flagsChanged, event: modifierEvent(keyCode: leftCommandKey, flags: 0))

        #expect(taps.isEmpty)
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
