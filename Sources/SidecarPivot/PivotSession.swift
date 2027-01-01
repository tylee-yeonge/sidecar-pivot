import AppKit
import CoreGraphics
import os

import PivotCore

/// 진단 로그. `log show --predicate 'subsystem == "io.github.tylee-yeonge.sidecar-pivot"'`로 읽는다.
let pivotLog = Logger(subsystem: "io.github.tylee-yeonge.sidecar-pivot", category: "session")

/// 세로 모드를 켜지 못한 이유.
enum PivotError: LocalizedError {
    /// 화면 기록 권한이 없다.
    case screenRecordingDenied
    /// 활성 디스플레이 가운데 Sidecar 화면이 없다.
    case sidecarNotFound
    /// 가상 디스플레이를 만들지 못했다.
    case virtualDisplayFailed
    /// 시스템이 화면 배치 변경을 거부했다.
    case layoutFailed
    /// ScreenCaptureKit의 공유 목록에 가상 디스플레이가 없다.
    case captureDisplayNotFound

    /// 사용자에게 보여 줄 설명
    var errorDescription: String? {
        switch self {
        case .screenRecordingDenied:
            return "화면 기록 권한이 없습니다. 시스템 설정에서 Sidecar Pivot을 허용한 뒤 앱을 다시 실행하세요."
        case .sidecarNotFound:
            return "Sidecar 화면을 찾지 못했습니다. 아이패드를 Sidecar로 먼저 연결하세요."
        case .virtualDisplayFailed:
            return "세로 가상 디스플레이를 만들지 못했습니다."
        case .layoutFailed:
            return "화면 배치를 바꾸지 못했습니다."
        case .captureDisplayNotFound:
            return "캡처할 가상 디스플레이를 찾지 못했습니다."
        }
    }
}

/// 세로 모드 한 번의 수명을 관리한다.
///
/// 가상 디스플레이, 화면 배치, 출력 창, 캡처를 차례로 만들고 반대 순서로 정리한다.
@MainActor
final class PivotSession {
    /// 세로 모드가 켜져 있는지 여부
    private(set) var isRunning = false
    /// 사용자 조작 없이 세로 모드가 꺼졌을 때 불린다. Sidecar 연결이 끊기거나 캡처가 중단된 경우다.
    var onStopped: (() -> Void)?

    /// Sidecar 화면의 디스플레이 ID
    private var sidecarID: CGDirectDisplayID = 0
    /// 세로 모드를 켜기 전 Sidecar 화면의 원점. 끌 때 되돌리는 데 쓴다.
    private var sidecarOrigin: CGPoint = .zero
    /// 세로 가상 디스플레이. 참조를 놓으면 화면이 사라진다.
    private var virtualDisplay: VirtualDisplay?
    /// Sidecar 화면을 덮는 출력 창
    private var viewer: ViewerWindow?
    /// 가상 디스플레이 캡처
    private var capture: ScreenCapture?
    /// 세로 화면 위의 커서 속도 보정
    private let cursorBooster = CursorBooster()
    /// 화면 구성 변경 알림의 등록 토큰
    private var screenObserver: NSObjectProtocol?

    /// 세로 모드를 켠다.
    ///
    /// - Parameters:
    ///   - direction: 화면을 돌리는 방향
    ///   - cursorGain: 세로 화면 위의 커서 이동 배율. 1이면 보정하지 않는다
    ///   - captureEnabled: false면 권한 확인과 캡처를 건너뛴다. 진단용이다
    /// - Throws: 켜지 못한 이유를 담은 `PivotError` 또는 ScreenCaptureKit 오류
    func start(direction: RotationDirection, cursorGain: CGFloat, captureEnabled: Bool) async throws {
        guard !isRunning else {
            return
        }
        // 권한이 없으면 화면을 만들기 전에 멈춘다. 요청 함수는 시스템 안내 창을 한 번 띄운다.
        if captureEnabled && !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            throw PivotError.screenRecordingDenied
        }
        guard let sidecar = DisplayControl.sidecarDisplay() else {
            throw PivotError.sidecarNotFound
        }
        sidecarID = sidecar
        sidecarOrigin = CGDisplayBounds(sidecar).origin
        isRunning = true
        do {
            try await bringUp(
                direction: direction,
                cursorGain: cursorGain,
                captureEnabled: captureEnabled
            )
        } catch {
            // 중간에 실패하면 만든 것을 모두 정리하고 배치를 되돌린다.
            await stop()
            throw error
        }
    }

    /// 세로 모드를 끈다. 가상 디스플레이를 없애고 Sidecar 화면을 원래 자리로 되돌린다.
    func stop() async {
        guard isRunning else {
            return
        }
        isRunning = false
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        screenObserver = nil
        cursorBooster.stop()
        capture?.stop()
        capture = nil
        viewer?.orderOut(nil)
        viewer = nil

        // 가상 디스플레이가 사라진 뒤에 Sidecar 화면을 옮긴다.
        // 사라지기 전에 옮기면 두 화면이 겹쳐 macOS가 좌표를 고친다.
        let virtualID = virtualDisplay?.displayID
        virtualDisplay = nil
        if let virtualID {
            _ = await DisplayControl.waitUntil { CGDisplayIsActive(virtualID) == 0 }
        }
        if CGDisplayIsActive(sidecarID) != 0 {
            DisplayControl.setOrigins([(sidecarID, sidecarOrigin)])
        }
        pivotLog.notice("stopped")
    }

    /// 실행 중인 출력 창의 회전 방향을 바꾼다.
    ///
    /// - Parameter direction: 화면을 돌리는 방향
    func setDirection(_ direction: RotationDirection) {
        viewer?.setAngle(PivotGeometry.rotationAngle(for: direction))
    }

    /// 세로 화면 위의 커서 이동 배율을 바꾼다. 실행 중이면 곧바로 반영한다.
    ///
    /// - Parameter gain: 새 이동 배율
    func setCursorGain(_ gain: CGFloat) {
        cursorBooster.setGain(gain)
    }

    /// 가상 디스플레이, 배치, 출력 창, 캡처를 차례로 만든다.
    private func bringUp(
        direction: RotationDirection,
        cursorGain: CGFloat,
        captureEnabled: Bool
    ) async throws {
        let sidecarBounds = CGDisplayBounds(sidecarID)

        // 1. Sidecar 화면의 가로와 세로를 맞바꾼 가상 디스플레이를 만든다.
        guard
            let display = VirtualDisplay(
                pointSize: PivotGeometry.portraitSize(of: sidecarBounds.size),
                sizeInMillimeters: PivotGeometry.portraitSize(of: CGDisplayScreenSize(sidecarID))
            )
        else {
            throw PivotError.virtualDisplayFailed
        }
        virtualDisplay = display
        let virtualID = display.displayID
        guard await DisplayControl.waitUntil({ CGDisplayIsActive(virtualID) != 0 }) else {
            throw PivotError.virtualDisplayFailed
        }

        // 2. 세로 화면을 Sidecar 화면 자리에 두고, Sidecar 화면을 모서리로 옮긴다.
        let layout = PivotGeometry.layout(
            sidecar: sidecarBounds,
            main: CGDisplayBounds(CGMainDisplayID())
        )
        let sidecar = sidecarID
        let isApplied = try await applyLayout(layout, virtualID: virtualID)
        let virtualBounds = CGDisplayBounds(virtualID)
        let parkedBounds = CGDisplayBounds(sidecar)
        pivotLog.notice(
            "layout applied=\(isApplied, privacy: .public) virtual=\(String(describing: virtualBounds), privacy: .public) sidecar=\(String(describing: parkedBounds), privacy: .public)"
        )

        // 세로 화면 위에서 커서 속도를 보정한다. 배율이 1이면 아무 일도 하지 않는다.
        cursorBooster.start(virtualID: virtualID, sidecarID: sidecar, gain: cursorGain)
        pivotLog.notice("cursor gain=\(Double(cursorGain), format: .fixed(precision: 2), privacy: .public)")

        // 3. Sidecar 화면 전체를 덮는 출력 창을 띄운다.
        let window = ViewerWindow(
            frame: viewerFrame(),
            angle: PivotGeometry.rotationAngle(for: direction)
        )
        window.onCursorEntered = { [weak self] in
            self?.pushCursorOut()
        }
        window.orderFrontRegardless()
        viewer = window
        pivotLog.notice("viewer=\(String(describing: window.frame), privacy: .public)")

        // 화면 구성이 바뀌면 창을 다시 맞추거나 세션을 끝낸다.
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleScreenChange()
            }
        }

        // 4. 가상 디스플레이를 캡처해 출력 창에 넘긴다.
        guard captureEnabled else {
            pivotLog.notice("started without capture")
            return
        }
        let capture = ScreenCapture()
        capture.onFrame = { [weak window] surface in
            window?.show(surface)
        }
        capture.onStopped = { [weak self] in
            Task { @MainActor in
                await self?.stopFromSystem()
            }
        }
        self.capture = capture
        try await capture.start(displayID: virtualID, pixelSize: display.pixelSize)
        pivotLog.notice("started")
    }

    /// 화면 배치를 적용하고 실제 좌표가 요청과 같아질 때까지 다시 시도한다.
    ///
    /// 가상 디스플레이가 생긴 직후에는 macOS가 자체 배치를 다시 적용해 요청을 덮어쓸 수 있다.
    /// 그래서 한 번 요청하고 끝내지 않고 결과를 확인한다.
    ///
    /// - Parameters:
    ///   - layout: 적용할 배치
    ///   - virtualID: 세로 가상 디스플레이의 ID
    /// - Returns: 실제 좌표가 요청과 같아지면 true. 끝까지 다르면 false이고, 이때는 macOS가 고친 좌표를 그대로 쓴다
    /// - Throws: 시스템이 설정 트랜잭션을 거부하면 `PivotError.layoutFailed`
    private func applyLayout(_ layout: PivotLayout, virtualID: CGDirectDisplayID) async throws -> Bool {
        let sidecar = sidecarID
        // 최대 10번, 한 번에 0.5초씩 기다린다.
        for _ in 0..<10 {
            guard
                DisplayControl.setOrigins([
                    (virtualID, layout.virtualOrigin),
                    (sidecar, layout.sidecarOrigin),
                ])
            else {
                throw PivotError.layoutFailed
            }
            let isApplied = await DisplayControl.waitUntil(timeout: 0.5) {
                CGDisplayBounds(virtualID).origin == layout.virtualOrigin
                    && CGDisplayBounds(sidecar).origin == layout.sidecarOrigin
            }
            if isApplied {
                return true
            }
        }
        return false
    }

    /// 출력 창이 덮어야 할 영역을 AppKit 좌표로 돌려준다. Sidecar 화면의 현재 영역과 같다.
    private func viewerFrame() -> CGRect {
        PivotGeometry.cocoaFrame(
            for: CGDisplayBounds(sidecarID),
            primaryHeight: CGDisplayBounds(CGMainDisplayID()).height
        )
    }

    /// Sidecar 화면에 들어온 커서를 가장 가까운 다른 화면으로 옮긴다.
    private func pushCursorOut() {
        guard let location = CGEvent(source: nil)?.location else {
            return
        }
        let sidecar = sidecarID
        let allowed = DisplayControl.activeDisplays()
            .filter { $0 != sidecar }
            .map { CGDisplayBounds($0) }
        guard let target = PivotGeometry.nearestPoint(to: location, in: allowed) else {
            return
        }
        CGWarpMouseCursorPosition(target)
        // 커서를 옮긴 직후 약 0.25초 동안 마우스 이동이 무시된다. 이 호출이 그 대기를 없앤다.
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    /// 화면 구성이 바뀌었을 때 불린다.
    private func handleScreenChange() {
        guard isRunning else {
            return
        }
        // Sidecar 화면이 사라졌으면 세로 모드를 끈다.
        guard CGDisplayIsActive(sidecarID) != 0 else {
            Task {
                await stopFromSystem()
            }
            return
        }
        viewer?.fit(to: viewerFrame())
    }

    /// 사용자 조작 없이 세로 모드를 끄고 소유자에게 알린다.
    private func stopFromSystem() async {
        guard isRunning else {
            return
        }
        await stop()
        onStopped?()
    }
}
