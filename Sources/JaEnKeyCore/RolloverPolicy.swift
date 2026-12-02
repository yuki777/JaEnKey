import Foundation

/// ⌘を押して離す前に次のキーが押され、そのキーより先に⌘が離されたとき（`TapDetector.Outcome.rollover`）に、
/// どうするか。https://github.com/yuki777/JaEnKey/issues/6 の対応を、実際に使って比べるための設定。
public enum RolloverPolicy: String, Sendable {
    /// 何もしない。「⌘+キー」として扱い、切り替えない（これまでどおり）。
    case ignore
    /// 単独タップと同じように切り替える（メニューの「敏感モード」。issue #6 の対応案 2）。
    /// 押されたキーが「⌘+キー」として前面のアプリに届くのは変わらない。
    /// ショートカットで⌘を先に離したときにも切り替わる。
    case switchInput = "switch"

    /// 設定の名前。メニューで切り替えると、この名前で保存される。
    public static let defaultsKey = "Rollover"

    /// 設定を読む。設定がないときと、知らない値のときは `ignore`。
    public init(defaults: UserDefaults = .standard) {
        self = defaults.string(forKey: Self.defaultsKey).flatMap(Self.init(rawValue:)) ?? .ignore
    }

    /// 設定を保存する。既定の `ignore` は、設定を消すことで表す。
    public func save(to defaults: UserDefaults = .standard) {
        switch self {
        case .ignore: defaults.removeObject(forKey: Self.defaultsKey)
        case .switchInput: defaults.set(rawValue, forKey: Self.defaultsKey)
        }
    }
}
