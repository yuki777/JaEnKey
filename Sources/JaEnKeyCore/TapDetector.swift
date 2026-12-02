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

    /// ⌘を離したときの判定。
    public enum Outcome: Equatable, Sendable {
        /// 単独タップ。
        case tap(Side)
        /// ⌘を押している間にキーが 1 つだけ押され、そのキーより先に⌘が離された。
        /// ⌘を離しきる前に次の文字を打った場合も、ショートカットで⌘を先に離した場合も、こうなる。
        /// - Parameters:
        ///   - held: ⌘を押していた時間（秒）。
        ///   - overlap: キーが押されてから⌘が離されるまでの時間（秒）。
        case rollover(Side, held: TimeInterval, overlap: TimeInterval)
    }

    /// これ以上押し続けてから離した場合はタップとみなさない（秒）。
    public static let maxHold: TimeInterval = 1.0

    /// Shift / Control / Option / Fn。Caps Lock はオンの間ずっと立ち続けるので含めない。
    private static let otherModifierFlags: UInt64 = 0x2_0000 | 0x4_0000 | 0x8_0000 | 0x80_0000

    private struct Hold {
        var side: Side
        var downAt: TimeInterval
        /// ⌘を押している間に押されて、まだ離されていないキー。あれば、もうタップにはならない。
        var key: (code: UInt16, downAt: TimeInterval)?
    }

    /// 押されたままの⌘。離されるまでに他の入力がなければタップになる。
    private var pending: Hold?

    public init() {}

    /// まだ単独タップになり得る⌘が押されていれば、それが押された時刻。
    public var holdingSince: TimeInterval? {
        guard let pending, pending.key == nil else { return nil }
        return pending.downAt
    }

    /// 修飾キーが変化したときに呼ぶ。⌘が離されて、単独タップか `rollover` になったら、それを返す。
    /// - Parameter flags: `CGEventFlags` の生の値。
    public mutating func flagsChanged(keyCode: UInt16, flags: UInt64, at time: TimeInterval) -> Outcome? {
        guard let side = Side(keyCode: keyCode) else {
            // ⌘以外の修飾キーが動いた
            pending = nil
            return nil
        }

        if flags & side.deviceBit != 0 {
            // 押下。急いで左右を続けて押すと、先の⌘を離しきる前に次の⌘を押すことがある。
            // そのときは後から押した側を候補にする（先に押していた側は、もう単独タップではない）。
            let isAlone = flags & Self.otherModifierFlags == 0
            pending = isAlone ? Hold(side: side, downAt: time) : nil
            return nil
        }

        // 解放。候補でない側（先に押していた⌘）が離されただけなら、候補はそのまま残す。
        guard let candidate = pending, candidate.side == side else { return nil }
        pending = nil
        let held = time - candidate.downAt
        guard flags & Self.otherModifierFlags == 0, held < Self.maxHold else { return nil }
        if let key = candidate.key {
            return .rollover(side, held: held, overlap: time - key.downAt)
        }
        return .tap(side)
    }

    /// キーが押されたときに呼ぶ。⌘を押している間なら、単独タップではなくなる。
    public mutating func keyDown(keyCode: UInt16, at time: TimeInterval) {
        // 覚えるのは、⌘を押してから最初のキーだけ。2 つ目のキーが来たら、⌘を押したまま操作しているので、
        // 候補ごと捨てる。押し続けによる繰り返しは、呼び出す側で除く（新しいキー押下ではないため）。
        guard pending != nil, pending?.key == nil else {
            pending = nil
            return
        }
        pending?.key = (keyCode, time)
    }

    /// キーが離されたときに呼ぶ。
    public mutating func keyUp(keyCode: UInt16) {
        // ⌘を押している間に押されたキーが、⌘より先に離された。ふつうの「⌘+キー」なので、候補を捨てる。
        // ⌘より前から押されていたキーが離されただけなら、何もしない。
        if pending?.key?.code == keyCode {
            pending = nil
        }
    }

    /// クリック・スクロールなど、タップを無効にする入力があったときに呼ぶ。
    public mutating func cancel() {
        pending = nil
    }
}
