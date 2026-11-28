import CoreGraphics

/// 英数キー/かなキーを押したのと同じイベントを送る。
public enum KeySender {
    public enum Key: UInt16, Sendable {
        case eisu = 102
        case kana = 104
    }

    /// 自分が送ったイベントに付ける目印。イベントタップ側で読み飛ばすために使う。
    public static let marker: Int64 = 0x4A61_456E // "JaEn"

    /// 押下と解放の 2 つのイベントを作る。
    static func makeEvents(for key: Key) -> [CGEvent] {
        [true, false].compactMap { keyDown in
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key.rawValue, keyDown: keyDown) else {
                return nil
            }
            // 作成時点で押されている修飾キーを引き継がないよう、フラグを空にする
            event.flags = []
            event.setIntegerValueField(.eventSourceUserData, value: marker)
            return event
        }
    }

    public static func post(_ key: Key) {
        for event in makeEvents(for: key) {
            event.post(tap: .cghidEventTap)
        }
    }
}
