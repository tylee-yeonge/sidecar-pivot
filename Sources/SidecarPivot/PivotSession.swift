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
    /// 배치를 다시 적용한 횟수를 세는 시간 범위(초)
    private static let reapplyWindow: TimeInterval = 30
    /// 시간 범위 안에서 배치를 다시 적용할 수 있는 최대 횟수.
    /// macOS가 배치를 계속 되돌리면 화면이 반복해서 깜빡인다. 이 횟수를 넘기면 다시 적용하지 않는다.
    private static let maxReapplies = 5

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
    /// 세로 화면과 Sidecar 화면 사이에 끼우는 완충 화면. 어디에도 출력하지 않는다.
    /// 세로 화면의 구석으로 민 커서는 Sidecar 화면 대신 이 화면에 들어간다.
    private var bufferDisplay: VirtualDisplay?
    /// Sidecar 화면을 덮는 출력 창
    private var viewer: ViewerWindow?
    /// 완충 화면을 덮는 창. 커서가 들어오는 것을 아는 데만 쓴다.
    private var bufferGuard: ViewerWindow?
    /// 가상 디스플레이 캡처
    private var capture: ScreenCapture?
    /// 세로 화면 위의 커서 속도 보정
    private let cursorBooster = CursorBooster()
    /// 메인 화면과 세로 화면의 경계에서 커서의 높이를 맞추는 객체.
    /// 커서는 속도 보정을 거쳐 옮긴다. 속도 보정이 이 이동을 사용자의 이동으로 보지 않게 하기 위해서다.
    private lazy var cursorAligner = CursorAligner { [cursorBooster] point in
        cursorBooster.warp(to: point)
    }
    /// 커서 높이 보정을 쓸지 여부
    private var isAlignmentEnabled = true
    /// 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm). nil이면 두 화면의 아래쪽 끝을 맞춘 값을 쓴다.
    private var alignmentOffset: CGFloat?
    /// 위치 맞추기로 구한 메인 화면의 실제 높이(mm). nil이면 macOS가 보고하는 크기를 쓴다.
    private var calibratedMainHeight: CGFloat?
    /// 위치 맞추기 화면. 떠 있는 동안에는 커서 높이 보정을 멈춘다.
    private var calibration: CalibrationOverlay?
    /// 화면 구성 변경 알림의 등록 토큰
    private var screenObserver: NSObjectProtocol?
    /// 배치를 적용하는 중인지 여부. 적용 중에 오는 화면 구성 변경 알림으로 다시 적용하지 않기 위해 쓴다.
    private var isApplyingLayout = false
    /// 화면 구성이 바뀌어 배치를 다시 적용한 시각들. 횟수 제한에 쓴다.
    private var reapplyTimes: [Date] = []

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
        reapplyTimes = []
        calibration?.cancel()
        cursorAligner.stop()
        cursorAligner.alignment = nil
        cursorBooster.stop()
        capture?.stop()
        capture = nil
        viewer?.orderOut(nil)
        viewer = nil
        bufferGuard?.orderOut(nil)
        bufferGuard = nil

        // 가상 디스플레이 두 개가 사라진 뒤에 Sidecar 화면을 옮긴다.
        // 사라지기 전에 옮기면 화면이 겹쳐 macOS가 좌표를 고친다.
        let removedIDs = [virtualDisplay?.displayID, bufferDisplay?.displayID].compactMap { $0 }
        virtualDisplay = nil
        bufferDisplay = nil
        if !removedIDs.isEmpty {
            _ = await DisplayControl.waitUntil {
                removedIDs.allSatisfy { CGDisplayIsActive($0) == 0 }
            }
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

    /// 커서 높이 보정의 설정을 바꾼다. 실행 중이면 곧바로 반영한다.
    ///
    /// - Parameters:
    ///   - isEnabled: 높이 보정을 쓸지 여부
    ///   - offset: 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm). nil이면 두 화면의 아래쪽 끝을 맞춘 값을 쓴다
    ///   - mainHeight: 위치 맞추기로 구한 메인 화면의 실제 높이(mm). nil이면 macOS가 보고하는 크기를 쓴다
    func setCursorAlignment(isEnabled: Bool, offset: CGFloat?, mainHeight: CGFloat?) {
        isAlignmentEnabled = isEnabled
        alignmentOffset = offset
        calibratedMainHeight = mainHeight
        refreshAlignment()
    }

    /// 위치 맞추기를 시작할 수 있는지 여부. 세로 모드가 켜져 있고 두 화면이 좌우로 붙어 있어야 한다.
    var canCalibrate: Bool {
        guard isRunning, calibration == nil, let geometry = alignmentGeometry(), geometry.virtualDensity > 0 else {
            return false
        }
        return geometry.virtual.minX == geometry.main.maxX || geometry.virtual.maxX == geometry.main.minX
    }

    /// 위치 맞추기 화면을 띄운다. 맞추는 동안에는 커서 높이 보정을 멈춘다.
    ///
    /// - Parameter onFinish: 끝나면 불린다. 인자는 맞춘 결과이고, 취소했거나 시작하지 못했으면 nil이다.
    ///   `offset`은 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm), `mainHeight`는 메인 화면의 실제 높이(mm)다
    func beginCalibration(onFinish: @escaping ((offset: CGFloat, mainHeight: CGFloat)?) -> Void) {
        guard canCalibrate, let geometry = alignmentGeometry() else {
            onFinish(nil)
            return
        }
        let main = geometry.main
        let virtual = geometry.virtual
        // 세로 화면의 선은 높이의 25%와 75% 자리에 둔다. 두 선이 멀수록 크기 비율의 오차가 작다.
        let virtualAnchors = (virtual.minY + virtual.height * 0.25, virtual.minY + virtual.height * 0.75)
        // 메인 화면의 선은 지금의 설정으로 계산한 자리에서 시작한다. 계산할 수 없으면 화면의 35%와 75% 자리에 둔다.
        let current = makeAlignment(geometry)
        let mainAnchors = (
            current?.mainY(forVirtualY: virtualAnchors.0) ?? main.minY + main.height * 0.35,
            current?.mainY(forVirtualY: virtualAnchors.1) ?? main.minY + main.height * 0.75
        )
        let overlay = CalibrationOverlay(
            main: main,
            virtual: virtual,
            mainAnchors: mainAnchors,
            virtualAnchors: virtualAnchors,
            primaryHeight: main.height
        )
        overlay.onFinish = { [weak self] anchors in
            guard let self else {
                return
            }
            self.calibration = nil
            var result: (offset: CGFloat, mainHeight: CGFloat)?
            if let anchors,
                let measured = EdgeAlignment.calibration(
                    main: main,
                    virtual: virtual,
                    virtualDensity: geometry.virtualDensity,
                    mainAnchors: anchors,
                    virtualAnchors: virtualAnchors
                )
            {
                result = (measured.offset, main.height / measured.mainDensity)
                pivotLog.notice(
                    "calibrated offset=\(Double(measured.offset), format: .fixed(precision: 0), privacy: .public)mm main=\(Double(measured.mainDensity), format: .fixed(precision: 2), privacy: .public)pt/mm"
                )
            }
            onFinish(result)
            // 취소했으면 이전 설정으로 보정을 다시 켠다. 저장했으면 소유자가 새 설정을 넘길 때 이미 켜졌다.
            self.refreshAlignment()
        }
        calibration = overlay
        cursorAligner.alignment = nil
        overlay.show()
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
                role: .portrait,
                pointSize: PivotGeometry.portraitSize(of: sidecarBounds.size),
                sizeInMillimeters: PivotGeometry.portraitSize(of: CGDisplayScreenSize(sidecarID))
            )
        else {
            throw PivotError.virtualDisplayFailed
        }
        virtualDisplay = display
        let virtualID = display.displayID

        // 2. 세로 화면과 Sidecar 화면 사이에 끼울 완충 화면을 만든다.
        // 물리 크기는 아이패드와 같은 밀도로 계산한 값이다. 어디에도 출력하지 않으므로 값의 쓰임은 없다.
        let bufferSize = PivotGeometry.bufferSize
        guard
            let buffer = VirtualDisplay(
                role: .buffer,
                pointSize: bufferSize,
                sizeInMillimeters: CGSize(
                    width: bufferSize.width / PivotGeometry.iPadPointsPerMillimeter,
                    height: bufferSize.height / PivotGeometry.iPadPointsPerMillimeter
                )
            )
        else {
            throw PivotError.virtualDisplayFailed
        }
        bufferDisplay = buffer
        let bufferID = buffer.displayID
        guard
            await DisplayControl.waitUntil({
                CGDisplayIsActive(virtualID) != 0 && CGDisplayIsActive(bufferID) != 0
            })
        else {
            throw PivotError.virtualDisplayFailed
        }

        // 3. 세로 화면을 Sidecar 화면 자리에 두고, 완충 화면과 Sidecar 화면을 모서리로 이어 놓는다.
        let layout = PivotGeometry.layout(
            sidecar: sidecarBounds,
            main: CGDisplayBounds(CGMainDisplayID())
        )
        let sidecar = sidecarID
        let isApplied = try await applyLayout(layout)
        pivotLog.notice("layout applied=\(isApplied, privacy: .public) \(self.boundsSummary(), privacy: .public)")

        // 세로 화면 위에서 커서 속도를 보정한다. 배율이 1이면 아무 일도 하지 않는다.
        cursorBooster.start(virtualID: virtualID, blockedIDs: [sidecar, bufferID], gain: cursorGain)
        pivotLog.notice("cursor gain=\(Double(cursorGain), format: .fixed(precision: 2), privacy: .public)")

        // 메인 화면과 세로 화면의 경계에서 커서의 높이를 맞춘다.
        cursorAligner.start()
        refreshAlignment()

        // 4. Sidecar 화면 전체를 덮는 출력 창을 띄운다.
        let window = ViewerWindow(
            frame: cocoaFrame(of: sidecar),
            angle: PivotGeometry.rotationAngle(for: direction)
        )
        window.onCursorEntered = { [weak self] in
            self?.pushCursorOut()
        }
        window.orderFrontRegardless()
        viewer = window
        pivotLog.notice("viewer=\(String(describing: window.frame), privacy: .public)")

        // 완충 화면에도 창을 덮는다. 이 창은 아무것도 그리지 않고 커서가 들어오는 것만 알린다.
        let guardWindow = ViewerWindow(frame: cocoaFrame(of: bufferID), angle: 0)
        guardWindow.onCursorEntered = { [weak self] in
            self?.pushCursorOut()
        }
        guardWindow.orderFrontRegardless()
        bufferGuard = guardWindow

        // 화면 구성이 바뀌면 배치와 창을 다시 맞추거나 세션을 끝낸다.
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleScreenChange()
            }
        }

        // 5. 가상 디스플레이를 캡처해 출력 창에 넘긴다.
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
    /// - Parameter layout: 적용할 배치
    /// - Returns: 실제 좌표가 요청과 같아지면 true. 끝까지 다르면 false이고, 이때는 macOS가 고친 좌표를 그대로 쓴다
    /// - Throws: 시스템이 설정 트랜잭션을 거부하면 `PivotError.layoutFailed`
    private func applyLayout(_ layout: PivotLayout) async throws -> Bool {
        guard let virtualID = virtualDisplay?.displayID, let bufferID = bufferDisplay?.displayID else {
            return false
        }
        let sidecar = sidecarID
        isApplyingLayout = true
        defer { isApplyingLayout = false }
        // 최대 10번, 한 번에 0.5초씩 기다린다.
        for _ in 0..<10 {
            guard
                DisplayControl.setOrigins([
                    (virtualID, layout.virtualOrigin),
                    (bufferID, layout.bufferOrigin),
                    (sidecar, layout.sidecarOrigin),
                ])
            else {
                throw PivotError.layoutFailed
            }
            let isApplied = await DisplayControl.waitUntil(timeout: 0.5) {
                CGDisplayBounds(virtualID).origin == layout.virtualOrigin
                    && CGDisplayBounds(bufferID).origin == layout.bufferOrigin
                    && CGDisplayBounds(sidecar).origin == layout.sidecarOrigin
            }
            if isApplied {
                return true
            }
        }
        return false
    }

    /// 세 화면의 현재 영역을 로그에 쓸 글자로 만든다.
    private func boundsSummary() -> String {
        let virtual = virtualDisplay.map { String(describing: CGDisplayBounds($0.displayID)) } ?? "none"
        let buffer = bufferDisplay.map { String(describing: CGDisplayBounds($0.displayID)) } ?? "none"
        return "virtual=\(virtual) buffer=\(buffer) sidecar=\(CGDisplayBounds(sidecarID))"
    }

    /// 화면 하나의 현재 영역을 AppKit 좌표로 돌려준다. 그 화면을 덮는 창의 영역으로 쓴다.
    ///
    /// - Parameter display: 디스플레이 ID
    /// - Returns: AppKit 좌표의 사각형
    private func cocoaFrame(of display: CGDirectDisplayID) -> CGRect {
        PivotGeometry.cocoaFrame(
            for: CGDisplayBounds(display),
            primaryHeight: CGDisplayBounds(CGMainDisplayID()).height
        )
    }

    /// 완충 화면이나 Sidecar 화면에 들어온 커서를 가장 가까운 다른 화면으로 옮긴다.
    private func pushCursorOut() {
        guard let location = CGEvent(source: nil)?.location else {
            return
        }
        let blocked = [sidecarID, bufferDisplay?.displayID].compactMap { $0 }
        let allowed = DisplayControl.activeDisplays()
            .filter { !blocked.contains($0) }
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
        // 화면 구성이 바뀌면 띄워 둔 선의 자리가 맞지 않게 된다. 위치 맞추기를 취소한다.
        calibration?.cancel()
        fitWindows()
        reapplyLayoutIfNeeded()
        refreshAlignment()
    }

    /// 출력 창과 완충 화면의 창을 각 화면의 현재 영역에 맞춘다.
    private func fitWindows() {
        viewer?.fit(to: cocoaFrame(of: sidecarID))
        if let bufferID = bufferDisplay?.displayID {
            bufferGuard?.fit(to: cocoaFrame(of: bufferID))
        }
    }

    /// 완충 화면과 Sidecar 화면이 있어야 할 자리에 없으면 배치를 다시 적용한다.
    ///
    /// 시스템 설정에서 배치를 바꾸면 Sidecar 화면이 세로 화면과 변을 맞댈 수 있다.
    /// 세로 화면의 자리는 사용자가 정한 대로 두고, 나머지 두 화면만 그 모서리에 다시 이어 놓는다.
    private func reapplyLayoutIfNeeded() {
        guard !isApplyingLayout, let virtualID = virtualDisplay?.displayID, let bufferID = bufferDisplay?.displayID
        else {
            return
        }
        let desired = PivotGeometry.parkedLayout(
            virtual: CGDisplayBounds(virtualID),
            sidecarSize: CGDisplayBounds(sidecarID).size,
            main: CGDisplayBounds(CGMainDisplayID())
        )
        let isInPlace =
            CGDisplayBounds(bufferID).origin == desired.bufferOrigin
            && CGDisplayBounds(sidecarID).origin == desired.sidecarOrigin
        guard !isInPlace else {
            return
        }
        // 최근에 다시 적용한 횟수를 센다. 제한을 넘겼으면 macOS와 배치를 주고받는 중이므로 멈춘다.
        let now = Date()
        reapplyTimes = reapplyTimes.filter { now.timeIntervalSince($0) < Self.reapplyWindow }
        guard reapplyTimes.count < Self.maxReapplies else {
            pivotLog.error("layout reapply skipped: too many attempts")
            return
        }
        reapplyTimes.append(now)
        // 화면 구성 변경 알림은 연달아 여러 번 온다. 작업이 시작되기 전에 온 알림이 같은 배치를 또 적용하지 않게 미리 표시한다.
        isApplyingLayout = true
        Task {
            let isApplied = (try? await applyLayout(desired)) ?? false
            isApplyingLayout = false
            pivotLog.notice("layout reapplied=\(isApplied, privacy: .public) \(self.boundsSummary(), privacy: .public)")
            fitWindows()
            refreshAlignment()
        }
    }

    /// 커서 높이 보정에 쓰는 두 화면의 영역과 포인트 밀도.
    private struct AlignmentGeometry {
        /// 메인 화면의 영역
        let main: CGRect
        /// 세로 가상 디스플레이의 영역
        let virtual: CGRect
        /// 메인 화면 1mm 안에 들어가는 포인트 수. 알 수 없으면 0이다
        let mainDensity: CGFloat
        /// 세로 화면 1mm 안에 들어가는 포인트 수
        let virtualDensity: CGFloat
    }

    /// 지금의 두 화면의 영역과 밀도를 읽는다.
    ///
    /// - Returns: 세로 화면이 없으면 nil
    private func alignmentGeometry() -> AlignmentGeometry? {
        guard let virtualID = virtualDisplay?.displayID else {
            return nil
        }
        let main = CGDisplayBounds(CGMainDisplayID())
        let virtual = CGDisplayBounds(virtualID)
        // 위치 맞추기로 잰 높이가 있으면 그 값을 쓴다. macOS가 보고하는 크기는 같은 모니터에서도 바뀔 때가 있다.
        let mainDensity =
            calibratedMainHeight.map { $0 > 0 ? main.height / $0 : 0 }
            ?? DisplayControl.mainPointsPerMillimeter()
        // 세로로 세운 아이패드의 실제 높이는 가로 Sidecar 화면의 폭과 같다.
        // 세로 화면의 해상도를 바꾸면 포인트 수가 달라지므로, 밀도는 현재 높이에서 계산한다.
        let heightInMillimeters = CGDisplayBounds(sidecarID).width / PivotGeometry.iPadPointsPerMillimeter
        let virtualDensity = heightInMillimeters > 0 ? virtual.height / heightInMillimeters : 0
        return AlignmentGeometry(
            main: main,
            virtual: virtual,
            mainDensity: mainDensity,
            virtualDensity: virtualDensity
        )
    }

    /// 지금의 설정으로 높이 환산 계산기를 만든다.
    ///
    /// - Parameter geometry: 두 화면의 영역과 밀도
    /// - Returns: 메인 화면의 밀도를 모르거나 두 화면이 좌우로 붙어 있지 않으면 nil
    private func makeAlignment(_ geometry: AlignmentGeometry) -> EdgeAlignment? {
        guard geometry.mainDensity > 0, geometry.virtualDensity > 0 else {
            return nil
        }
        let offset =
            alignmentOffset
            ?? EdgeAlignment.bottomAlignedOffset(
                mainHeight: geometry.main.height,
                mainDensity: geometry.mainDensity,
                virtualHeight: geometry.virtual.height,
                virtualDensity: geometry.virtualDensity
            )
        return EdgeAlignment(
            main: geometry.main,
            virtual: geometry.virtual,
            mainDensity: geometry.mainDensity,
            virtualDensity: geometry.virtualDensity,
            offset: offset
        )
    }

    /// 현재 화면 배치와 설정으로 커서 높이 보정의 계산기를 다시 만든다.
    ///
    /// 세로 모드가 꺼져 있거나, 보정을 꺼 두었거나, 위치 맞추기 화면이 떠 있거나,
    /// 메인 화면의 밀도를 모르거나, 두 화면이 좌우로 붙어 있지 않으면 보정하지 않는다.
    private func refreshAlignment() {
        guard isRunning, isAlignmentEnabled, calibration == nil, let geometry = alignmentGeometry() else {
            cursorAligner.alignment = nil
            return
        }
        let alignment = makeAlignment(geometry)
        if alignment != cursorAligner.alignment {
            cursorAligner.alignment = alignment
            pivotLog.notice(
                "cursor alignment active=\(alignment != nil, privacy: .public) offset=\(Double(alignment?.offset ?? 0), format: .fixed(precision: 0), privacy: .public)mm main=\(Double(geometry.mainDensity), format: .fixed(precision: 2), privacy: .public)pt/mm portrait=\(Double(geometry.virtualDensity), format: .fixed(precision: 2), privacy: .public)pt/mm"
            )
        }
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
