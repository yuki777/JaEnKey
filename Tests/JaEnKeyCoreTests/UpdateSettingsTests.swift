import Foundation
import Testing

/// 配布する Info.plist の更新設定。メニューで選んだとき以外は通信しないことを、設定の面から固定する。
struct UpdateSettingsTests {
    private let info: [String: Any]

    init() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Support/Info.plist")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        info = try #require(plist as? [String: Any])
    }

    @Test func feedIsTheAppcastAttachedToTheLatestRelease() {
        #expect(info["SUFeedURL"] as? String
            == "https://github.com/yuki777/JaEnKey/releases/latest/download/appcast.xml")
    }

    @Test func automaticChecksAndInstallsAreOff() {
        #expect(info["SUEnableAutomaticChecks"] as? Bool == false)
        #expect(info["SUAutomaticallyUpdate"] == nil)
        #expect(info["SUAllowsAutomaticUpdates"] == nil)
    }

    @Test func publicKeyIsAnEd25519Key() throws {
        let key = try #require(info["SUPublicEDKey"] as? String)
        #expect(Data(base64Encoded: key)?.count == 32)
    }
}
