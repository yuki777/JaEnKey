import Foundation
import JaEnKeyCore
import Testing

struct RolloverPolicyTests {
    /// テストごとに、空の設定領域を作って渡す。
    private func policy(setting value: String?) -> RolloverPolicy {
        let suite = "JaEnKeyTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        if let value {
            defaults.set(value, forKey: RolloverPolicy.defaultsKey)
        }
        return RolloverPolicy(defaults: defaults)
    }

    @Test func ignoresWhenNothingIsSet() {
        #expect(policy(setting: nil) == .ignore)
    }

    @Test func switchesWhenSetToSwitch() {
        #expect(policy(setting: "switch") == .switchInput)
    }

    @Test func ignoresWhenSetToAnUnknownValue() {
        #expect(policy(setting: "on") == .ignore)
    }
}
