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
    /// 커서가 넘어가면 안 되는 화면들의 ID. 완충 화면과 옮겨 둔 Sidecar 화면이다.
    private var blockedIDs: Set<CGDirectDisplayID> = []
    /// 확인 사이에 기억하는 보정 상태. 직전 위치와 아직 보내지 못한 이동량을 담는다.
    private var boost = CursorBoost()
    /// 입력 억제 시간을 0으로 맞춘 이벤트 소스. 설정이 유지되도록 참조를 잡아 둔다.
    private let eventSources: [CGEventSource]

    /// 속도 보정을 준비한다. 커서를 옮긴 뒤 마우스 입력이 멈추지 않게 설정한다.
    init() {
        // macOS는 프로그램이 커서를 옮기면 그 뒤 0.25초 동안 마우스 입력을 무시한다.
        // 보정은 초당 수십 번 커서를 옮기므로, 이 멈춤이 남아 있으면 커서가 뚝뚝 끊기며 움직인다.
        // 억제 시간은 이벤트 소스의 상태마다 따로 있어서 두 상태 모두 0으로 맞춘다.
        eventSources = [CGEventSourceStateID.hidSystemState, .combinedSessionState].compactMap { state in
            let source = CGEventSource(stateID: state)
            source?.localEventsSuppressionInterval = 0
            return source
        }
        Self.disableLegacySuppression()
    }

    /// 이벤트 소스가 생기기 전부터 있던 전역 억제 시간도 0으로 맞춘다.
    ///
    /// 이 설정을 바꾸는 함수는 SDK 헤더에서 빠져 있어 이름으로 찾아 부른다. 함수가 없으면 건너뛴다.
    private static func disableLegacySuppression() {
        typealias Setter = @convention(c) (Double) -> Int32
        // -2는 이미 로드된 모든 라이브러리에서 심볼을 찾으라는 뜻(RTLD_DEFAULT)이다.
        guard
            let symbol = dlsym(
                UnsafeMutableRawPointer(bitPattern: -2),
                "CGSetLocalEventsSuppressionInterval"
            )
        else {
            return
        }
        _ = unsafeBitCast(symbol, to: Setter.self)(0)
    }

    /// 세로 화면에 대한 속도 보정을 시작한다.
    ///
    /// - Parameters:
    ///   - virtualID: 세로 가상 디스플레이의 ID
    ///   - blockedIDs: 커서가 넘어가면 안 되는 화면들의 ID
    ///   - gain: 이동 배율
    func start(virtualID: CGDirectDisplayID, blockedIDs: Set<CGDirectDisplayID>, gain: CGFloat) {
        queue.async { [self] in
            self.virtualID = virtualID
            self.blockedIDs = blockedIDs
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

    /// 커서를 다른 자리로 옮기고 속도 보정의 상태를 지운다.
    ///
    /// 높이 보정이 커서를 옮길 때 쓴다. 상태를 지우지 않으면 속도 보정이 이 이동을 사용자의 이동으로 보고 커서를 더 보낸다.
    /// 위치 확인과 같은 큐에서 실행한다. 옮기는 도중에 위치 확인이 끼어들지 않는다.
    ///
    /// - Parameter point: 커서를 옮길 자리(Core Graphics 전역 좌표)
    func warp(to point: CGPoint) {
        queue.sync {
            CGWarpMouseCursorPosition(point)
            // 이 호출은 커서를 옮긴 뒤의 입력 멈춤을 없앤다. 다만 이 앱이 맨 앞에 나와 있을 때만 듣는다.
            CGAssociateMouseAndMouseCursorPosition(1)
            boost = CursorBoost()
        }
    }

    /// 타이머를 현재 상태에 맞춘다. 배율이 1이면 타이머를 돌리지 않는다.
    private func updateTimer() {
        let shouldRun = isActive && gain > 1
        if shouldRun, timer == nil {
            boost = CursorBoost()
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
        // 세로 화면, 완충 화면, 옮겨 둔 Sidecar 화면을 뺀 나머지가 커서가 넘어가도 되는 화면이다.
        let others = DisplayControl.activeDisplays()
            .filter { $0 != virtualID && !blockedIDs.contains($0) }
            .map { CGDisplayBounds($0) }
        guard
            let target = boost.step(
                current: current,
                gain: gain,
                virtual: CGDisplayBounds(virtualID),
                others: others
            )
        else {
            return
        }
        CGWarpMouseCursorPosition(target)
        // 이 호출도 커서를 옮긴 뒤의 입력 멈춤을 없앤다. 다만 이 앱이 맨 앞에 나와 있을 때만 듣는다.
        // 평소에는 init()에서 맞춘 억제 시간 0이 멈춤을 막는다.
        CGAssociateMouseAndMouseCursorPosition(1)
    }
}
