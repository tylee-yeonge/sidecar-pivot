import AppKit
import CoreGraphics

import PivotCore

/// 메인 화면과 세로 화면의 경계에서 커서의 높이를 실제 위치에 맞게 옮긴다.
///
/// 마우스 이동 이벤트가 올 때마다 직전 위치와 지금 위치를 비교한다. 옮길 자리는 `EdgeAlignment`가 계산한다.
/// 이동 이벤트는 커서가 화면의 변에 막혀 움직이지 못할 때도 이동량과 함께 온다.
/// 그래서 macOS의 배치에서 닿지 않은 변에서도 건너편으로 미는 움직임을 알 수 있다.
/// 마우스 이동을 받는 데는 손쉬운 사용 권한이 필요 없다.
@MainActor
final class CursorAligner {
    /// 받을 이벤트의 종류. 버튼을 누른 채 끄는 이동도 포함한다.
    private static let eventMask: NSEvent.EventTypeMask = [
        .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
    ]

    /// 현재 화면 배치와 위치 설정으로 만든 계산기. nil이면 커서를 옮기지 않는다.
    var alignment: EdgeAlignment?

    /// 커서를 옮기는 함수. 속도 보정의 상태도 함께 지우도록 밖에서 받는다.
    private let warp: (CGPoint) -> Void
    /// 다른 앱이 앞에 나와 있을 때의 이벤트를 받는 모니터
    private var globalMonitor: Any?
    /// 이 앱의 창이 앞에 나와 있을 때의 이벤트를 받는 모니터. 전역 모니터는 이 앱으로 오는 이벤트를 주지 않는다.
    private var localMonitor: Any?
    /// 직전 이벤트 때의 커서 위치. 커서를 옮겼으면 옮긴 자리다.
    private var lastLocation: CGPoint?

    /// 높이 보정 객체를 만든다.
    ///
    /// - Parameter warp: 커서를 주어진 자리로 옮기는 함수
    init(warp: @escaping (CGPoint) -> Void) {
        self.warp = warp
    }

    /// 마우스 이동을 받기 시작한다.
    func start() {
        guard globalMonitor == nil else {
            return
        }
        lastLocation = nil
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: Self.eventMask) { [weak self] event in
            let deltaX = event.deltaX
            // 이벤트 모니터는 메인 스레드에서 불린다.
            MainActor.assumeIsolated {
                self?.handleMove(deltaX: deltaX)
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: Self.eventMask) { [weak self] event in
            let deltaX = event.deltaX
            MainActor.assumeIsolated {
                self?.handleMove(deltaX: deltaX)
            }
            // 이벤트는 바꾸지 않고 그대로 넘긴다.
            return event
        }
    }

    /// 마우스 이동을 그만 받는다.
    func stop() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        globalMonitor = nil
        localMonitor = nil
        lastLocation = nil
    }

    /// 마우스 이동 한 번을 처리한다. 필요하면 커서를 건너편 화면의 같은 높이로 옮긴다.
    ///
    /// - Parameter deltaX: 이번 이동의 가로 이동량
    private func handleMove(deltaX: CGFloat) {
        guard let current = CGEvent(source: nil)?.location else {
            return
        }
        guard let alignment, let previous = lastLocation,
            let target = alignment.target(previous: previous, current: current, deltaX: deltaX)
        else {
            lastLocation = current
            return
        }
        warp(target)
        lastLocation = target
        pivotLog.info(
            "cursor aligned from=(\(Int(current.x), privacy: .public), \(Int(current.y), privacy: .public)) to=(\(Int(target.x), privacy: .public), \(Int(target.y), privacy: .public))"
        )
    }
}
