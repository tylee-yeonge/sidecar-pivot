import AppKit
import IOSurface
import QuartzCore

/// 화면 하나를 통째로 덮는 창. 커서가 들어오는 것을 알린다.
///
/// Sidecar 화면에서는 세로 화면의 프레임을 90도 돌려 보여 준다.
/// 완충 화면에서는 아무것도 그리지 않고 커서 진입만 알린다.
final class ViewerWindow: NSWindow {
    /// 프레임을 그리는 뷰
    private let viewerView: ViewerView

    /// 커서가 이 창 위에 들어오거나 움직일 때 불린다.
    var onCursorEntered: (() -> Void)? {
        get { viewerView.onCursorEntered }
        set { viewerView.onCursorEntered = newValue }
    }

    /// 출력 창을 만든다.
    ///
    /// - Parameters:
    ///   - frame: 창이 덮을 영역(AppKit 좌표). 덮을 화면의 영역과 같다
    ///   - angle: 내용의 회전 각도(라디안)
    init(frame: CGRect, angle: CGFloat) {
        viewerView = ViewerView(frame: CGRect(origin: .zero, size: frame.size), angle: angle)
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        contentView = viewerView
        // 메뉴바와 Dock보다 위에 둔다. Sidecar 화면에 남은 다른 창과 메뉴바를 모두 가린다.
        level = .screenSaver
        // 모든 Space에서 보이고, Mission Control과 창 전환 목록에 나오지 않는다.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        isOpaque = true
        backgroundColor = .black
        hasShadow = false
        // 창을 닫아도 객체를 해제하지 않는다. 수명은 소유자가 관리한다.
        isReleasedWhenClosed = false
    }

    /// 이 창은 키 입력을 받지 않는다. 다른 앱의 포커스를 빼앗지 않기 위해서다.
    override var canBecomeKey: Bool { false }

    /// 이 창은 주 창이 되지 않는다.
    override var canBecomeMain: Bool { false }

    /// 새 프레임을 화면에 그린다.
    ///
    /// - Parameter surface: 캡처한 프레임의 픽셀 버퍼
    func show(_ surface: IOSurfaceRef) {
        viewerView.show(surface)
    }

    /// 창을 새 영역에 맞춘다. 화면 배치가 바뀌었을 때 부른다.
    ///
    /// - Parameter frame: 창이 덮을 영역(AppKit 좌표)
    func fit(to frame: CGRect) {
        setFrame(frame, display: true)
    }

    /// 내용의 회전 각도를 바꾼다.
    ///
    /// - Parameter angle: 회전 각도(라디안)
    func setAngle(_ angle: CGFloat) {
        viewerView.angle = angle
    }
}

/// 캡처한 프레임을 회전시켜 그리는 뷰. 커서 진입도 감지한다.
private final class ViewerView: NSView {
    /// 커서가 뷰 위에 들어오거나 움직일 때 불린다.
    var onCursorEntered: (() -> Void)?

    /// 내용의 회전 각도(라디안). 바꾸면 곧바로 다시 배치한다.
    var angle: CGFloat {
        didSet { layoutContent() }
    }

    /// 프레임을 내용으로 갖는 레이어. 뷰 중앙에서 회전한다.
    private let contentLayer = CALayer()

    /// 뷰를 만든다.
    ///
    /// - Parameters:
    ///   - frame: 뷰의 영역
    ///   - angle: 내용의 회전 각도(라디안)
    init(frame: CGRect, angle: CGFloat) {
        self.angle = angle
        super.init(frame: frame)

        // 레이어를 직접 소유하는 뷰로 만든다. layer를 먼저 넣고 wantsLayer를 켜야 한다.
        let rootLayer = CALayer()
        rootLayer.backgroundColor = NSColor.black.cgColor
        layer = rootLayer
        wantsLayer = true

        // 프레임을 레이어 크기에 꽉 채운다. 가상 디스플레이와 픽셀 수가 같아 비율이 유지된다.
        contentLayer.contentsGravity = .resize
        // 속성이 바뀔 때의 기본 애니메이션을 끈다. 켜 두면 프레임마다 0.25초 전환이 끼어든다.
        contentLayer.actions = [
            "contents": NSNull(),
            "bounds": NSNull(),
            "position": NSNull(),
            "transform": NSNull(),
        ]
        rootLayer.addSublayer(contentLayer)
        layoutContent()

        // 앱이 비활성 상태여도 커서 진입과 이동을 받는다.
        addTrackingArea(
            NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self
            )
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// 뷰 크기가 바뀌면 내용 레이어를 다시 배치한다.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutContent()
    }

    /// 커서가 뷰에 들어오면 알린다.
    override func mouseEntered(with event: NSEvent) {
        onCursorEntered?()
    }

    /// 커서가 뷰 위에서 움직이면 알린다.
    override func mouseMoved(with event: NSEvent) {
        onCursorEntered?()
    }

    /// 새 프레임을 내용 레이어에 넣는다.
    ///
    /// - Parameter surface: 캡처한 프레임의 픽셀 버퍼
    func show(_ surface: IOSurfaceRef) {
        contentLayer.contents = surface
    }

    /// 내용 레이어를 뷰 중앙에 놓고 회전시킨다.
    ///
    /// 레이어의 크기는 뷰의 가로와 세로를 맞바꾼 값이다. 90도 돌리면 뷰를 꽉 채운다.
    private func layoutContent() {
        contentLayer.bounds = CGRect(x: 0, y: 0, width: bounds.height, height: bounds.width)
        contentLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        contentLayer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
    }
}
