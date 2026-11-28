import AppKit

// 2 つ動くと英数/かなキーが二重に送られるので、既に動いていれば後から起動した方が終了する。
// Finder や Spotlight からの起動は macOS が防ぐ（Info.plist の LSMultipleInstancesProhibited）。
// ここで防ぐのは、実行ファイルを直接起動した場合。
if let bundleID = Bundle.main.bundleIdentifier {
    let myPID = ProcessInfo.processInfo.processIdentifier
    let isAlreadyRunning = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        .contains { $0.processIdentifier != myPID && !$0.isTerminated }
    if isAlreadyRunning {
        exit(0)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// Dock に出さず、メニューバーだけに常駐する
app.setActivationPolicy(.accessory)
app.run()
