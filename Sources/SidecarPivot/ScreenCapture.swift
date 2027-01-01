import CoreMedia
import CoreVideo
import Foundation
import IOSurface
import ScreenCaptureKit

/// 디스플레이 하나의 화면을 ScreenCaptureKit으로 캡처한다.
///
/// 화면 기록 권한이 필요하다. 권한 확인은 호출하는 쪽이 한다.
final class ScreenCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    /// 새 프레임이 올 때마다 메인 큐에서 불린다. 인자는 프레임의 픽셀 버퍼다.
    var onFrame: ((IOSurfaceRef) -> Void)?
    /// 시스템이 스트림을 끊었을 때 메인 큐에서 불린다. `stop()`으로 끝낸 경우에는 불리지 않는다.
    var onStopped: (() -> Void)?

    /// 실행 중인 스트림. 메인 큐에서만 읽고 쓴다.
    private var stream: SCStream?
    /// 프레임 콜백을 받는 큐
    private let sampleQueue = DispatchQueue(
        label: "io.github.tylee-yeonge.sidecar-pivot.capture",
        qos: .userInteractive
    )

    /// 캡처를 시작한다.
    ///
    /// - Parameters:
    ///   - displayID: 캡처할 디스플레이
    ///   - pixelSize: 출력 프레임의 픽셀 크기
    /// - Throws: 대상 디스플레이를 찾지 못하면 `PivotError.captureDisplayNotFound`.
    ///   ScreenCaptureKit이 실패하면 그 오류
    @MainActor
    func start(displayID: CGDirectDisplayID, pixelSize: CGSize) async throws {
        // 방금 만든 가상 디스플레이는 공유 목록에 늦게 나올 수 있다. 최대 2초 동안 다시 찾는다.
        var target: SCDisplay?
        for _ in 0..<20 {
            let content = try await SCShareableContent.excludingDesktopWindows(
                false,
                onScreenWindowsOnly: true
            )
            target = content.displays.first { $0.displayID == displayID }
            if target != nil {
                break
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard let target else {
            throw PivotError.captureDisplayNotFound
        }

        let configuration = SCStreamConfiguration()
        configuration.width = Int(pixelSize.width)
        configuration.height = Int(pixelSize.height)
        // 초당 최대 60프레임. Sidecar 화면의 주사율과 같다.
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        // 커서는 가상 디스플레이 위에 있으므로 프레임에 함께 그려야 아이패드에 보인다.
        configuration.showsCursor = true
        // 큐가 깊으면 오래된 프레임이 쌓여 지연이 늘어난다. 허용 범위의 최솟값을 쓴다.
        configuration.queueDepth = 3

        let filter = SCContentFilter(display: target, excludingWindows: [])
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
        try await stream.startCapture()
        self.stream = stream
    }

    /// 캡처를 끝낸다.
    @MainActor
    func stop() {
        guard let stream else {
            return
        }
        // 먼저 참조를 비워 두면 뒤따라 오는 중단 콜백을 무시할 수 있다.
        self.stream = nil
        stream.stopCapture { _ in }
    }

    /// 프레임이 도착하면 불린다. 내용이 바뀐 완전한 프레임만 메인 큐로 넘긴다.
    func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of type: SCStreamOutputType
    ) {
        guard type == .screen, sampleBuffer.isValid,
            let attachments = CMSampleBufferGetSampleAttachmentsArray(
                sampleBuffer,
                createIfNecessary: false
            ) as? [[SCStreamFrameInfo: Any]],
            let rawStatus = attachments.first?[.status] as? Int,
            SCFrameStatus(rawValue: rawStatus) == .complete,
            let pixelBuffer = sampleBuffer.imageBuffer,
            let surface = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue()
        else {
            return
        }
        DispatchQueue.main.async { [weak self] in
            self?.onFrame?(surface)
        }
    }

    /// 시스템이 스트림을 끊으면 불린다. 잠자기나 디스플레이 제거 때 일어난다.
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            // 이미 stop()으로 끝낸 스트림이면 무시한다.
            guard let self, self.stream === stream else {
                return
            }
            self.stream = nil
            self.onStopped?()
        }
    }
}
