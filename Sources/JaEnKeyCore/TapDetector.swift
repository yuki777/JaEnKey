import Foundation

/// ⌘キーの「単独タップ」を判定する。
///
/// 押下か解放か、左か右かは、毎回そのイベントのフラグから決める。
/// 自前の真偽値を反転させて覚えると、イベントを 1 つ取りこぼしただけで以後ずっと逆になるため。
public struct TapDetector {
    public enum Side: Equatable, Sendable {
        case left
        case right

        init?(keyCode: UInt16) {
            switch keyCode {
            case 55: self = .left
            case 54: self = .right
            default: return nil
            }
        }

        /// フラグの中で、この側の⌘が押されていることを示すビット。
        var deviceBit: UInt64 {
            switch self {
            case .left: 0x08
            case .right: 0x10
            }
        }
    }

    /// これ以上押し続けてから離した場合はタップとみなさない（秒）。
    public static let maxHold: TimeInterval = 1.0

    /// Shift / Control / Option / Fn。Caps Lock はオンの間ずっと立ち続けるので含めない。
    private static let otherModifierFlags: UInt64 = 0x2_0000 | 0x4_0000 | 0x8_0000 | 0x80_0000

    /// 押されたままの⌘。離されるまでに他の入力がなければタップになる。
    private var pending: (side: Side, downAt: TimeInterval)?

    public init() {}

    /// ⌘が押されていて、まだ単独タップになり得る状態か。
    public var isHolding: Bool { pending != nil }

    /// 修飾キーが変化したときに呼ぶ。単独タップが成立したら、その側を返す。
    /// - Parameter flags: `CGEventFlags` の生の値。
    public mutating func flagsChanged(keyCode: UInt16, flags: UInt64, at time: TimeInterval) -> Side? {
        guard let side = Side(keyCode: keyCode) else {
            // ⌘以外の修飾キーが動いた
            pending = nil
            return nil
        }

        if flags & side.deviceBit != 0 {
            // 押下。急いで左右を続けて押すと、先の⌘を離しきる前に次の⌘を押すことがある。
            // そのときは後から押した側を候補にする（先に押していた側は、もう単独タップではない）。
            let isAlone = flags & Self.otherModifierFlags == 0
            pending = isAlone ? (side, time) : nil
            return nil
        }

        // 解放。候補でない側（先に押していた⌘）が離されただけなら、候補はそのまま残す。
        guard let candidate = pending, candidate.side == side else { return nil }
        pending = nil
        guard flags & Self.otherModifierFlags == 0, time - candidate.downAt < Self.maxHold else { return nil }
        return side
    }

    /// キー押下・クリック・スクロールなど、タップを無効にする入力があったときに呼ぶ。
    public mutating func cancel() {
        pending = nil
    }
}
