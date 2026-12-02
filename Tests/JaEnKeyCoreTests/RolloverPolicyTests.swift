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

    /// 保存してから読み直した結果を返す。
    private func reloaded(after policies: [RolloverPolicy]) -> (policy: RolloverPolicy, stored: String?) {
        let suite = "JaEnKeyTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for policy in policies {
            policy.save(to: defaults)
        }
        return (RolloverPolicy(defaults: defaults), defaults.string(forKey: RolloverPolicy.defaultsKey))
    }

    @Test func savedSwitchIsReadBack() {
        let result = reloaded(after: [.switchInput])
        #expect(result.policy == .switchInput)
        #expect(result.stored == "switch")
    }

    @Test func savingIgnoreRemovesTheSetting() {
        let result = reloaded(after: [.switchInput, .ignore])
        #expect(result.policy == .ignore)
        #expect(result.stored == nil)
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
