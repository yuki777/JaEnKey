import CoreGraphics
import Foundation
import os

public let log = Logger(subsystem: "com.yuki777.JaEnKey", category: "main")

/// キーボードとマウスのイベントを見て、⌘の単独タップを報告する。
/// イベントは見るだけで、止めたり書き換えたりしない。
@MainActor
public final class EventTap {
    private let onTap: (TapDetector.Side) -> Void
    private let keyDownCount: () -> UInt32
    private var detector = TapDetector()
    private var keyDownsAtLastModifierChange: UInt32 = 0
    private var port: CFMachPort?

    /// - Parameter keyDownCount: キーボード全体でキーが押された累計回数を返す。
    public init(
        keyDownCount: @escaping () -> UInt32 = {
            CGEventSource.counterForEventType(.hidSystemState, eventType: .keyDown)
        },
        onTap: @escaping (TapDetector.Side) -> Void
    ) {
        self.keyDownCount = keyDownCount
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
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // 止められていた間の入力は見えていないので、途中の判定は捨てる
            detector.cancel()
            if let port {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            log.notice("event tap was disabled (type \(type.rawValue)); re-enabled")

        case .flagsChanged:
            let keyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            let flags = event.flags.rawValue
            log.debug("flagsChanged keyCode=\(keyCode) flags=\(flags, format: .hex)")

            // 前回の修飾キーの変化からキーが押されていれば、単独タップではない。
            // 他のアプリのイベントタップに先に消されて、ここに届かなかったキー押下もこれで分かる。
            let keyDowns = keyDownCount()
            if keyDowns != keyDownsAtLastModifierChange {
                detector.cancel()
            }
            keyDownsAtLastModifierChange = keyDowns

            let now = ProcessInfo.processInfo.systemUptime
            if let side = detector.flagsChanged(keyCode: keyCode, flags: flags, at: now) {
                onTap(side)
            }

        case .scrollWheel:
            // トラックパッドを弾いて指を離したあと、慣性で流れ続けるスクロールは操作ではないので数えない
            if event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0 { return }
            detector.cancel()

        default:
            // 自分が送った英数/かなキーは「他の入力」に数えない
            if event.getIntegerValueField(.eventSourceUserData) == KeySender.marker { return }
            detector.cancel()
        }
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
