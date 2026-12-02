import Foundation

/// ⌘を離しきる前に次のキーが押され、そのキーより先に⌘が離されたとき（`TapDetector.Outcome.rollover`）に、
/// どうするか。https://github.com/yuki777/JaEnKey/issues/6 の対応を、実際に使って比べるための設定。
public enum RolloverPolicy: String, Sendable {
    /// 何もしない。「⌘+キー」として扱い、切り替えない（これまでどおり）。
    case ignore
    /// 単独タップと同じように切り替える（issue #6 の対応案 2）。
    /// 押されたキーが「⌘+キー」として前面のアプリに届くのは変わらない。
    /// ショートカットで⌘を先に離したときにも切り替わる。
    case switchInput = "switch"

    /// 設定の名前。`defaults write com.yuki777.JaEnKey Rollover -string switch` で変え、起動し直すと反映される。
    public static let defaultsKey = "Rollover"

    /// 設定を読む。設定がないときと、知らない値のときは `ignore`。
    public init(defaults: UserDefaults = .standard) {
        self = defaults.string(forKey: Self.defaultsKey).flatMap(Self.init(rawValue:)) ?? .ignore
    }
}
