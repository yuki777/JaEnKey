import CoreGraphics
import Foundation
import os

public let log = Logger(subsystem: "com.yuki777.JaEnKey", category: "main")

/// キーボードとマウスのイベントを見て、⌘の単独タップを報告する。
/// イベントは見るだけで、止めたり書き換えたりしない。
@MainActor
public final class EventTap {
    private let onTap: (TapDetector.Side) -> Void
    private var detector = TapDetector()
    /// 直近に、タップにならなかった⌘の解放があった時刻（診断用）。
    private var failedReleaseAt: TimeInterval?
    private var port: CFMachPort?

    public init(onTap: @escaping (TapDetector.Side) -> Void) {
        self.onTap = onTap
    }

    public var isRunning: Bool { port != nil }

    /// 監視を始める。権限がなくイベントタップを作れなければ false を返す。
    @discardableResult
    public func start() -> Bool {
        if port != nil { return true }

        // ⌘と組み合わせて使われる入力。どれかが来たら単独タップではない。
        // ボタンを離すイベントも見るのは、ドラッグの途中で⌘を押してドロップした場合を除くため。
        let types: [CGEventType] = [
            .flagsChanged, .keyDown, .scrollWheel,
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
            cancelTap(because: "event tap was disabled")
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

            if let side = detector.flagsChanged(keyCode: keyCode, flags: flags, at: now) {
                onTap(side)
            } else if let side = TapDetector.Side(keyCode: keyCode), flags & side.deviceBit == 0 {
                log.info("command released without a tap (keyCode=\(keyCode))")
                failedReleaseAt = now
            }

        case .scrollWheel:
            // トラックパッドを弾いて指を離したあと、慣性で流れ続けるスクロールは操作ではないので数えない
            if event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0 { return }
            let phase = event.getIntegerValueField(.scrollWheelEventScrollPhase)
            let moved = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) != 0
                || event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2) != 0
            cancelTap(because: "scroll (phase \(phase), moved \(moved))")

        default:
            // 自分が送った英数/かなキーは「他の入力」に数えない
            if event.getIntegerValueField(.eventSourceUserData) == KeySender.marker { return }

            if type == .keyDown, let failedReleaseAt {
                let milliseconds = Int((now - failedReleaseAt) * 1000)
                if milliseconds < 200 {
                    log.info("keyDown \(milliseconds)ms after a command release that was not a tap")
                }
                self.failedReleaseAt = nil
            }
            cancelTap(because: type == .keyDown ? "keyDown" : "input of type \(type.rawValue)")
        }
    }

    /// 単独タップの候補を取り消す。⌘を押している最中だった場合は、理由を診断ログに残す。
    /// 診断ログに書くのは入力の種類だけで、どのキーかは書かない。
    private func cancelTap(because reason: String) {
        if detector.isHolding {
            log.info("no tap: \(reason, privacy: .public) while command was held")
        }
        detector.cancel()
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
