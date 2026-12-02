import CoreGraphics
import Foundation
import os

public let log = Logger(subsystem: "com.yuki777.JaEnKey", category: "main")

/// キーボードとマウスのイベントを見て、⌘の単独タップを報告する。
/// イベントは見るだけで、止めたり書き換えたりしない。
@MainActor
public final class EventTap {
    /// ⌘を押して離す前に次のキーが押されたときの扱い（メニューの「敏感モード」）。変えると、次の⌘の解放から反映される。
    public var rolloverPolicy: RolloverPolicy
    private let onTap: (TapDetector.Side) -> Void
    private var detector = TapDetector()
    /// 直近に、タップにならなかった⌘の解放があった時刻（診断用）。
    private var failedReleaseAt: TimeInterval?
    private var port: CFMachPort?

    public init(rolloverPolicy: RolloverPolicy = .ignore, onTap: @escaping (TapDetector.Side) -> Void) {
        self.rolloverPolicy = rolloverPolicy
        self.onTap = onTap
    }

    public var isRunning: Bool { port != nil }

    /// 監視を始める。権限がなくイベントタップを作れなければ false を返す。
    @discardableResult
    public func start() -> Bool {
        if port != nil { return true }

        // ⌘と組み合わせて使われる入力。どれかが来たら単独タップではない。
        // ボタンを離すイベントも見るのは、ドラッグの途中で⌘を押してドロップした場合を除くため。
        // キーを離すイベントは、⌘とキーのどちらが先に離されたかを知るために見る。
        let types: [CGEventType] = [
            .flagsChanged, .keyDown, .keyUp, .scrollWheel,
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
            .leftMouseUp, .rightMouseUp, .otherMouseUp,
        ]
        // 14 はシステム定義イベント（NX_SYSDEFINED）。音量・輝度などの特殊キーがこれで届く。
        let mask = types.reduce(CGEventMask(1) << 14) { $0 | CGEventMask(1) << $1.rawValue }

        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        self.port = port
        return true
    }

    func handle(type: CGEventType, event: CGEvent) {
        let now = ProcessInfo.processInfo.systemUptime

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // 止められていた間の入力は見えていないので、途中の判定は捨てる
            cancelTap(because: "event tap was disabled", at: now)
            if let port {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            log.notice("event tap was disabled (type \(type.rawValue)); re-enabled")

        case .flagsChanged:
            let keyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            let flags = event.flags.rawValue
            // keyDowns はキーボード全体のキー押下の累計。イベントが届くより数十ミリ秒遅れて増えるため、
            // 判定には使えない（使うと、直前に打ったキーのせいでタップを取り消してしまう）。調査用に記録だけする。
            log.debug(
                "flagsChanged keyCode=\(keyCode) flags=\(flags, format: .hex) keyDowns=\(CGEventSource.counterForEventType(.hidSystemState, eventType: .keyDown)) eventTime=\(event.timestamp)"
            )

            switch detector.flagsChanged(keyCode: keyCode, flags: flags, at: now) {
            case .tap(let side):
                onTap(side)
            case .rollover(let side, let held, let overlap):
                // 何日か使った結果をあとで数えられるよう、ディスクに残るレベル（notice）で書く
                log.notice(
                    "rollover: command released \(Self.milliseconds(overlap))ms after a keyDown and before its keyUp (keyCode=\(keyCode), held \(Self.milliseconds(held))ms, rollover=\(self.rolloverPolicy.rawValue, privacy: .public))"
                )
                switch rolloverPolicy {
                case .ignore: failedReleaseAt = now
                case .switchInput: onTap(side)
                }
            case .miss(_, let held, let reason):
                // 他の入力が何もないのにタップにならなかった場合だけは、あとで数えられるよう notice で残す
                log.log(
                    level: reason == .heldTooLong ? .default : .info,
                    "command released without a tap (keyCode=\(keyCode), held \(Self.milliseconds(held))ms, reason=\(reason.rawValue, privacy: .public))"
                )
                failedReleaseAt = now
            case nil:
                // 押下か、候補でない側の⌘の解放（あとから反対側の⌘が押された、押下を見ていない、など）
                if let side = TapDetector.Side(keyCode: keyCode), flags & side.deviceBit == 0 {
                    log.info("command released without a tap (keyCode=\(keyCode), reason=not the candidate)")
                    failedReleaseAt = now
                }
            }

        case .scrollWheel:
            // トラックパッドを弾いて指を離したあと、慣性で流れ続けるスクロールは操作ではないので数えない
            if event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0 { return }
            let phase = event.getIntegerValueField(.scrollWheelEventScrollPhase)
            let moved = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) != 0
                || event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2) != 0
            cancelTap(because: "scroll (phase \(phase), moved \(moved))", at: now)

        case .keyDown, .keyUp:
            // 自分が送った英数/かなキーは「他の入力」に数えない
            if event.getIntegerValueField(.eventSourceUserData) == KeySender.marker { return }
            // どのキーかは、⌘とどちらが先に離されたかを見分けるためだけに使い、診断ログには書かない
            let keyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            if type == .keyUp {
                detector.keyUp(keyCode: keyCode)
                return
            }

            if let failedReleaseAt {
                let milliseconds = Self.milliseconds(now - failedReleaseAt)
                if milliseconds < 200 {
                    log.info("keyDown \(milliseconds)ms after a command release that was not a tap")
                }
                self.failedReleaseAt = nil
            }
            // 押し続けによる繰り返しは、新しいキー押下ではない。⌘より前から押されているキーの繰り返しを、
            // ⌘を押している間に押されたキーと取り違えないよう、候補を捨てる。
            if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
                cancelTap(because: "key repeat", at: now)
                return
            }
            logNoTap(because: "keyDown", at: now)
            detector.keyDown(keyCode: keyCode, at: now)

        default:
            // クリックと、音量・輝度などの特殊キー
            cancelTap(because: "input of type \(type.rawValue)", at: now)
        }
    }

    /// 単独タップの候補を取り消す。
    private func cancelTap(because reason: String, at now: TimeInterval) {
        logNoTap(because: reason, at: now)
        detector.cancel()
    }

    /// 単独タップになり得る⌘を押している最中だった場合に、タップにならなくなった理由を診断ログに残す。
    /// 診断ログに書くのは入力の種類と、⌘を押してからの時間だけで、どのキーかは書かない。
    private func logNoTap(because reason: String, at now: TimeInterval) {
        if let downAt = detector.holdingSince {
            log.info(
                "no tap: \(reason, privacy: .public) while command was held (\(Self.milliseconds(now - downAt))ms after command down)"
            )
        }
    }

    private nonisolated static func milliseconds(_ interval: TimeInterval) -> Int {
        Int(interval * 1000)
    }
}

private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if let userInfo {
        let tap = Unmanaged<EventTap>.fromOpaque(userInfo).takeUnretainedValue()
        // ランループソースをメインのランループに載せているので、必ずメインスレッドで呼ばれる。
        // イベントはこの呼び出しの間しか使わないので、スレッドをまたぐ受け渡しにはならない。
        nonisolated(unsafe) let event = event
        MainActor.assumeIsolated {
            tap.handle(type: type, event: event)
        }
    }
    return Unmanaged.passUnretained(event)
}
