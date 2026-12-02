import AppKit
import Carbon.HIToolbox
import JaEnKeyCore
import ServiceManagement
import Sparkle

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    /// アップデートの確認と入れ替えを受け持つ（Sparkle）。
    /// 確認するのは、メニューで選ばれたときだけ（Info.plist の SUEnableAutomaticChecks が false）。
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

    private var statusItem: NSStatusItem?
    private var permissionTimer: Timer?
    private var isReady = false
    private var tapStartFailed = false

    private let eventTap = EventTap(rolloverPolicy: RolloverPolicy()) { side in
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
        // メニューバーに表示するかどうかを、この名前で macOS が覚えておく（次回の起動でも同じ状態になる）
        statusItem.autosaveName = "JaEnKey"
        statusItem.behavior = .removalAllowed
        statusItem.button?.image = NSImage(systemSymbolName: "command", accessibilityDescription: "JaEnKey")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        self.statusItem = statusItem

        // どの版の、どの設定で動いていたときのログかを、あとから見分けられるようにする
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        log.notice(
            "launched: version=\(version, privacy: .public) build=\(build, privacy: .public) rollover=\(self.eventTap.rolloverPolicy.rawValue, privacy: .public) listen=\(self.canListen) post=\(self.canPost)"
        )
        // 未許可なら、システムの許可ダイアログを出す（アプリごとに初回だけ表示される）
        if !canListen { CGRequestListenEventAccess() }
        if !canPost { CGRequestPostEventAccess() }

        // 診断用: 入力ソースが実際に切り替わったことを記録する
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(inputSourceChanged),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil, suspensionBehavior: .deliverImmediately)

        refresh()
    }

    @objc private func inputSourceChanged() {
        let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        let id = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
            .map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? "?"
        log.info("input source is now \(id, privacy: .public)")
    }

    /// 起動中にもう一度開かれたら（Spotlight や Finder から）、隠してあるアイコンを表示し直す。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        log.notice("reopened; showing the menu bar icon")
        statusItem?.isVisible = true
        return false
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
        // 権限が足りない間は、メニューバーのアイコンを薄く表示する。
        // アイコンを隠していると許可の案内にたどり着けないので、その間は必ず表示する。
        statusItem?.button?.appearsDisabled = !isReadyNow
        if !isReadyNow {
            statusItem?.isVisible = true
        }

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

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        menu.addItem(makeInfoItem("JaEnKey \(version)"))
        // 選べるかどうかは Sparkle が決める（確認している間は選べなくなる）
        let checkForUpdates = NSMenuItem(
            title: "アップデートを確認…",
            action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
        checkForUpdates.target = updaterController
        menu.addItem(checkForUpdates)
        menu.addItem(.separator())

        let permissionItemsStart = menu.numberOfItems
        if !canListen {
            menu.addItem(makeItem("入力監視を許可…", #selector(openInputMonitoringSettings)))
            menu.addItem(makeInfoItem("許可したあと、JaEnKey を起動し直してください"))
        } else if !eventTap.isRunning {
            menu.addItem(makeInfoItem("キーの監視を開始できません。JaEnKey を起動し直してください"))
        }
        if !canPost {
            menu.addItem(makeItem("アクセシビリティを許可…", #selector(openAccessibilitySettings)))
        }
        if menu.numberOfItems > permissionItemsStart {
            menu.addItem(.separator())
        }

        let launchAtLogin = makeItem("ログイン時に起動", #selector(toggleLaunchAtLogin))
        launchAtLogin.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(launchAtLogin)

        // 敏感モード。試験中の設定（https://github.com/yuki777/JaEnKey/issues/6）
        let rollover = makeItem("敏感モード: ⌘ を押して離す前に次のキーを打っても切り替える（試験中）", #selector(toggleRolloverPolicy))
        rollover.state = eventTap.rolloverPolicy == .switchInput ? .on : .off
        rollover.toolTip = "⌘ をタップしてすぐ文字を打ち、⌘ を離す前に次のキーを押してしまった場合にも切り替えます。"
            + "ショートカットで ⌘ をキーより先に離したときにも切り替わります。"
        menu.addItem(rollover)

        // メニューが開いている時点では必ず表示中なので、常にチェック付き。選ぶと隠す。
        let showInMenuBar = makeItem("メニューバーに表示", #selector(hideFromMenuBar))
        showInMenuBar.state = .on
        menu.addItem(showInMenuBar)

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

    /// アイコンを隠す。メニューが唯一の操作手段なので、戻し方を伝えてから隠す。
    @objc private func hideFromMenuBar() {
        let alert = NSAlert()
        alert.messageText = "メニューバーのアイコンを隠しますか？"
        alert.informativeText = "隠している間も JaEnKey は動き続けます。"
            + "もう一度表示するには、Spotlight や「アプリケーション」フォルダから JaEnKey をもう一度開いてください。"
        alert.addButton(withTitle: "隠す")
        alert.addButton(withTitle: "キャンセル")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            log.notice("menu bar icon hidden")
            statusItem?.isVisible = false
        }
    }

    /// 選んだらすぐ反映する。どの設定で動いていたときのログかを見分けられるよう、切り替えたことを記録する。
    @objc private func toggleRolloverPolicy() {
        let policy: RolloverPolicy = eventTap.rolloverPolicy == .switchInput ? .ignore : .switchInput
        policy.save()
        eventTap.rolloverPolicy = policy
        log.notice("rollover setting changed: rollover=\(policy.rawValue, privacy: .public)")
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
