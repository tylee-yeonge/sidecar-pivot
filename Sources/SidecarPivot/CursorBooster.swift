import CoreGraphics
import Foundation

import PivotCore

/// 세로 화면 위에서 커서 이동 속도를 높인다.
///
/// 커서 위치를 짧은 간격으로 확인한다. 세로 화면 안에서 움직였으면 그 거리의
/// (배율 - 1)배만큼 커서를 더 보낸다. 위치만 읽고 쓰므로 권한이 필요 없다.
final class CursorBooster {
    /// 커서 위치를 확인하는 간격(초). 화면 주사율 60Hz의 두 배로 확인한다.
    private static let interval: TimeInterval = 1.0 / 120.0

    /// 타이머와 상태를 다루는 큐. 아래 변수는 모두 이 큐에서만 읽고 쓴다.
    private let queue = DispatchQueue(
        label: "io.github.tylee-yeonge.sidecar-pivot.cursor",
        qos: .userInteractive
    )
    /// 위치 확인 타이머. 세로 모드가 켜져 있고 배율이 1보다 클 때만 돈다.
    private var timer: DispatchSourceTimer?
    /// 세로 모드가 켜져 있는지 여부
    private var isActive = false
    /// 이동 배율
    private var gain: CGFloat = 1
    /// 세로 가상 디스플레이의 ID
    private var virtualID: CGDirectDisplayID = 0
    /// 옮겨 둔 Sidecar 화면의 ID. 커서가 넘어가면 안 되는 화면이다.
    private var sidecarID: CGDirectDisplayID = 0
    /// 직전에 확인한 커서 위치
    private var previous: CGPoint?

    /// 세로 화면에 대한 속도 보정을 시작한다.
    ///
    /// - Parameters:
    ///   - virtualID: 세로 가상 디스플레이의 ID
    ///   - sidecarID: 옮겨 둔 Sidecar 화면의 ID
    ///   - gain: 이동 배율
    func start(virtualID: CGDirectDisplayID, sidecarID: CGDirectDisplayID, gain: CGFloat) {
        queue.async { [self] in
            self.virtualID = virtualID
            self.sidecarID = sidecarID
            self.gain = gain
            isActive = true
            updateTimer()
        }
    }

    /// 속도 보정을 끝낸다.
    func stop() {
        queue.async { [self] in
            isActive = false
            updateTimer()
        }
    }

    /// 이동 배율을 바꾼다. 실행 중이면 곧바로 반영한다.
    ///
    /// - Parameter gain: 새 이동 배율
    func setGain(_ gain: CGFloat) {
        queue.async { [self] in
            self.gain = gain
            updateTimer()
        }
    }

    /// 타이머를 현재 상태에 맞춘다. 배율이 1이면 타이머를 돌리지 않는다.
    private func updateTimer() {
        let shouldRun = isActive && gain > 1
        if shouldRun, timer == nil {
            previous = nil
            let source = DispatchSource.makeTimerSource(queue: queue)
            source.schedule(deadline: .now(), repeating: Self.interval, leeway: .milliseconds(1))
            source.setEventHandler { [weak self] in
                self?.tick()
            }
            source.resume()
            timer = source
        } else if !shouldRun, let source = timer {
            source.cancel()
            timer = nil
        }
    }

    /// 커서 위치를 확인하고, 세로 화면 안에서 움직였으면 더 보낸다.
    private func tick() {
        guard let current = CGEvent(source: nil)?.location else {
            return
        }
        guard let previous, previous != current else {
            self.previous = current
            return
        }
        // 세로 화면과 옮겨 둔 Sidecar 화면을 뺀 나머지가 커서가 넘어가도 되는 화면이다.
        let others = DisplayControl.activeDisplays()
            .filter { $0 != virtualID && $0 != sidecarID }
            .map { CGDisplayBounds($0) }
        guard
            let target = PivotGeometry.boostedPoint(
                previous: previous,
                current: current,
                gain: gain,
                virtual: CGDisplayBounds(virtualID),
                others: others
            )
        else {
            self.previous = current
            return
        }
        CGWarpMouseCursorPosition(target)
        // 커서를 옮긴 직후 약 0.25초 동안 마우스 이동이 무시된다. 이 호출이 그 대기를 없앤다.
        CGAssociateMouseAndMouseCursorPosition(1)
        // 다음 확인에서 방금 보낸 거리를 다시 세지 않도록 옮긴 위치를 기억한다.
        self.previous = target
    }
}
