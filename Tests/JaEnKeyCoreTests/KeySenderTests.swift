import CoreGraphics
import Testing

@testable import JaEnKeyCore

struct KeySenderTests {
    @Test func eisuIsSentAsPressThenReleaseOfKeyCode102() {
        let events = KeySender.makeEvents(for: .eisu)
        #expect(events.map(\.type) == [.keyDown, .keyUp])
        #expect(events.map { $0.getIntegerValueField(.keyboardEventKeycode) } == [102, 102])
    }

    @Test func kanaIsSentAsPressThenReleaseOfKeyCode104() {
        let events = KeySender.makeEvents(for: .kana)
        #expect(events.map(\.type) == [.keyDown, .keyUp])
        #expect(events.map { $0.getIntegerValueField(.keyboardEventKeycode) } == [104, 104])
    }
}
