import AppKit
import JaEnKeyCore
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var permissionTimer: Timer?
    private var isReady = false
    private var tapStartFailed = false

    private let eventTap = EventTap { side in
        switch side {
        case .left:
            log.notice("left command tap -> eisu")
            KeySender.post(.eisu)
        case .right:
            log.notice("right command tap -> kana")
            KeySender.post(.kana)
        }
    }

    /// キーを「見る」権限（システム設定の「入力監視」）があるか。
    /// この確認はアプリ起動時の結果を返し続けるので、許可したあとはアプリを起動し直す必要がある。
    private var canListen: Bool { CGPreflightListenEventAccess() }

    /// キーを「送る」権限（システム設定の「アクセシビリティ」）があるか。
    /// `CGPreflightPostEventAccess` も起動時の結果を返し続けるので、その時々の状態を返す
    /// `AXIsProcessTrusted` で見る。「アクセシビリティ」の許可は、キーを送る権限も兼ねている。
    private var canPost: Bool { AXIsProcessTrusted() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "JaEnKey")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        self.statusItem = statusItem

        log.notice("launched: listen=\(self.canListen) post=\(self.canPost)")
        // 未許可なら、システムの許可ダイアログを出す（アプリごとに初回だけ表示される）
        if !canListen { CGRequestListenEventAccess() }
        if !canPost { CGRequestPostEventAccess() }

        refresh()
    }

    /// 権限の状態を確かめ、監視の開始とアイコンの表示に反映する。
    @objc private func refresh() {
        // 作成に一度失敗したら繰り返さない（失敗のたびに資源が漏れるため）
        if !eventTap.isRunning, !tapStartFailed, canListen {
            if eventTap.start() {
                log.notice("event tap started")
            } else {
                tapStartFailed = true
                log.error("could not create the event tap")
            }
        }

        let isReadyNow = eventTap.isRunning && canPost
        if isReadyNow != isReady {
            isReady = isReadyNow
            log.notice("\(isReadyNow ? "ready" : "not ready", privacy: .public)")
        }
        // 権限が足りない間は、メニューバーのアイコンを薄く表示する
        statusItem?.button?.appearsDisabled = !isReadyNow

        // 準備ができるまでは 1 秒ごとに確かめ、できたら止める
        if isReadyNow {
            permissionTimer?.invalidate()
            permissionTimer = nil
        } else if permissionTimer == nil {
            permissionTimer = Timer.scheduledTimer(
                timeInterval: 1, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        }
    }

    // MARK: - メニュー

    /// メニューを開くたびに、その時点の権限とログイン時起動の状態で作り直す。
    func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
        menu.removeAllItems()

        if !canListen {
            menu.addItem(makeItem("入力監視を許可…", #selector(openInputMonitoringSettings)))
            menu.addItem(makeInfoItem("許可したあと、JaEnKey を起動し直してください"))
        } else if !eventTap.isRunning {
            menu.addItem(makeInfoItem("キーの監視を開始できません。JaEnKey を起動し直してください"))
        }
        if !canPost {
            menu.addItem(makeItem("アクセシビリティを許可…", #selector(openAccessibilitySettings)))
        }
        if menu.numberOfItems > 0 {
            menu.addItem(.separator())
        }

        let launchAtLogin = makeItem("ログイン時に起動", #selector(toggleLaunchAtLogin))
        launchAtLogin.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(launchAtLogin)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "JaEnKey を終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
    }

    private func makeItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    /// 選べない、説明だけの項目。
    private func makeInfoItem(_ title: String) -> NSMenuItem {
        NSMenuItem(title: title, action: nil, keyEquivalent: "")
    }

    @objc private func openInputMonitoringSettings() {
        openPrivacySettings("Privacy_ListenEvent")
    }

    @objc private func openAccessibilitySettings() {
        openPrivacySettings("Privacy_Accessibility")
    }

    private func openPrivacySettings(_ pane: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            log.error("launch at login failed: \(error.localizedDescription, privacy: .public)")
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
}
