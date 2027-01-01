import AppKit

import PivotCore

/// 위치 맞추기 화면.
///
/// 두 화면에 같은 번호의 가로선을 두 개씩 띄운다. 세로 화면의 선은 움직이지 않는다.
/// 사용자는 메인 화면의 선을 위아래로 끌어, 옆에 놓인 아이패드의 같은 번호 선과 일직선이 되게 맞춘다.
/// 세로 화면에 띄운 선은 캡처되어 아이패드에 그대로 보인다.
@MainActor
final class CalibrationOverlay {
    /// 메인 화면 가장자리에 띄우는 띠의 폭(포인트)
    private static let stripWidth: CGFloat = 220
    /// 띠와 안내 창 사이의 간격(포인트)
    private static let controlGap: CGFloat = 24
    /// 안내 창의 글이 차지하는 폭(포인트)
    private static let messageWidth: CGFloat = 300
    /// 안내 창의 안쪽 여백(포인트)
    private static let controlPadding: CGFloat = 20
    /// 안내 창의 모서리 반지름(포인트)
    private static let controlCornerRadius: CGFloat = 16

    /// 사용자가 끝냈을 때 불린다. 인자는 메인 화면 위 두 선의 y 좌표(Core Graphics 전역 좌표)다.
    /// 위쪽 선이 먼저다. 취소했으면 nil이다.
    var onFinish: (((CGFloat, CGFloat)?) -> Void)?

    /// 메인 화면의 영역. 띠 안의 좌표를 전역 좌표로 바꾸는 데 쓴다.
    private let main: CGRect
    /// 메인 화면의 가장자리에 띄우는 띠. 끌 수 있는 선 두 개를 그린다.
    private let stripWindow: NSPanel
    /// 띠의 내용을 그리고 끌기를 처리하는 뷰
    private let stripView: CalibrationStripView
    /// 세로 화면을 덮는 투명한 창. 움직이지 않는 선 두 개를 그린다.
    private let portraitWindow: NSWindow
    /// 안내 글과 "완료", "취소" 버튼을 담는 창
    private let controlWindow: NSPanel

    /// 위치 맞추기 화면을 만든다. 화면에는 `show()`를 부를 때 나타난다.
    ///
    /// - Parameters:
    ///   - main: 메인 화면의 영역(Core Graphics 전역 좌표)
    ///   - virtual: 세로 가상 디스플레이의 영역
    ///   - mainAnchors: 메인 화면 위 두 선의 처음 y 좌표. 위쪽 선이 먼저다
    ///   - virtualAnchors: 세로 화면 위 두 선의 y 좌표. 위쪽 선이 먼저다
    ///   - primaryHeight: 메인 화면의 높이(포인트). AppKit 좌표로 바꾸는 데 쓴다
    init(
        main: CGRect,
        virtual: CGRect,
        mainAnchors: (CGFloat, CGFloat),
        virtualAnchors: (CGFloat, CGFloat),
        primaryHeight: CGFloat
    ) {
        self.main = main
        // 세로 화면이 메인 화면의 오른쪽에 있으면 띠를 메인 화면의 오른쪽 끝에 붙인다.
        let isVirtualOnRight = virtual.minX >= main.maxX
        let stripRect = CGRect(
            x: isVirtualOnRight ? main.maxX - Self.stripWidth : main.minX,
            y: main.minY,
            width: Self.stripWidth,
            height: main.height
        )

        stripView = CalibrationStripView(
            frame: CGRect(origin: .zero, size: stripRect.size),
            lines: [mainAnchors.0 - main.minY, mainAnchors.1 - main.minY],
            startsAtRightEdge: isVirtualOnRight
        )
        // 앱이 앞에 나와 있지 않아도 누르고 끌 수 있게 비활성 패널로 만든다.
        stripWindow = NSPanel(
            contentRect: PivotGeometry.cocoaFrame(for: stripRect, primaryHeight: primaryHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        stripWindow.contentView = stripView
        stripWindow.isOpaque = false
        stripWindow.backgroundColor = .clear
        stripWindow.hasShadow = false
        // 메뉴바와 Dock보다 위에 둔다. 선을 화면의 맨 위와 맨 아래까지 끌 수 있다.
        stripWindow.level = .statusBar
        stripWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        stripWindow.isReleasedWhenClosed = false

        let portraitView = CalibrationPortraitView(
            frame: CGRect(origin: .zero, size: virtual.size),
            lines: [virtualAnchors.0 - virtual.minY, virtualAnchors.1 - virtual.minY],
            // 세로 화면의 선은 메인 화면 쪽 변에서 시작한다.
            startsAtRightEdge: !isVirtualOnRight
        )
        portraitWindow = NSWindow(
            contentRect: PivotGeometry.cocoaFrame(for: virtual, primaryHeight: primaryHeight),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        portraitWindow.contentView = portraitView
        portraitWindow.isOpaque = false
        portraitWindow.backgroundColor = .clear
        portraitWindow.hasShadow = false
        portraitWindow.level = .statusBar
        // 이 창은 보여 주기만 한다. 아래에 있는 창을 그대로 누를 수 있다.
        portraitWindow.ignoresMouseEvents = true
        portraitWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        portraitWindow.isReleasedWhenClosed = false

        // 제목 막대가 없는 둥근 패널로 만든다. 바탕을 잡고 끌어 옮길 수 있다.
        controlWindow = KeyablePanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        controlWindow.isOpaque = false
        controlWindow.backgroundColor = .clear
        controlWindow.hasShadow = true
        controlWindow.level = .statusBar
        controlWindow.isMovableByWindowBackground = true
        controlWindow.hidesOnDeactivate = false
        controlWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        controlWindow.isReleasedWhenClosed = false

        // 바탕은 뒤의 화면이 비치는 시스템 재질을 쓴다. 밝은 모드와 어두운 모드를 따라간다.
        let background = NSVisualEffectView()
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        // 모서리는 가림 그림으로 둥글게 깎는다. 뒤의 화면이 비치는 재질과 창의 그림자가 함께 이 모양을 따른다.
        background.maskImage = Self.roundedMask(radius: Self.controlCornerRadius)

        let title = NSTextField(labelWithString: "위치 맞추기")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        let message = NSTextField(
            wrappingLabelWithString:
                "모니터 가장자리의 선을 위아래로 끌어, 아이패드에 보이는 같은 번호의 선과 일직선이 되게 맞추세요."
        )
        message.font = .systemFont(ofSize: 13)
        message.textColor = .secondaryLabelColor
        message.preferredMaxLayoutWidth = Self.messageWidth
        let cancelButton = NSButton(title: "취소", target: nil, action: nil)
        // Esc 키로 취소할 수 있다.
        cancelButton.keyEquivalent = "\u{1b}"
        let doneButton = NSButton(title: "완료", target: nil, action: nil)
        // Return 키로 누를 수 있는 기본 버튼이다. 패널이 앞에 나와 있지 않아도 강조색으로 보이게 색을 정한다.
        doneButton.keyEquivalent = "\r"
        doneButton.bezelColor = .controlAccentColor
        let buttons = NSStackView(views: [cancelButton, doneButton])
        buttons.spacing = 10
        // 두 버튼의 폭을 같게 맞춘다.
        cancelButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 76).isActive = true
        doneButton.widthAnchor.constraint(equalTo: cancelButton.widthAnchor).isActive = true

        // 제목과 글은 왼쪽에, 버튼은 오른쪽 아래에 둔다. 네 변에 같은 여백을 준다.
        for view in [title, message, buttons] {
            view.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(view)
        }
        let padding = Self.controlPadding
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: background.topAnchor, constant: padding),
            title.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: padding),
            message.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            message.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: padding),
            message.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -padding),
            message.widthAnchor.constraint(equalToConstant: Self.messageWidth),
            buttons.topAnchor.constraint(equalTo: message.bottomAnchor, constant: 18),
            buttons.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -padding),
            buttons.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -padding),
        ])
        controlWindow.contentView = background
        controlWindow.setContentSize(background.fittingSize)

        // 안내 창은 띠의 안쪽 옆, 화면 높이의 가운데에 둔다. 띠의 선을 가리지 않는다.
        let controlSize = controlWindow.frame.size
        let controlX =
            isVirtualOnRight
            ? stripRect.minX - Self.controlGap - controlSize.width
            : stripRect.maxX + Self.controlGap
        let controlRect = CGRect(
            x: controlX,
            y: main.midY - controlSize.height / 2,
            width: controlSize.width,
            height: controlSize.height
        )
        controlWindow.setFrameOrigin(
            PivotGeometry.cocoaFrame(for: controlRect, primaryHeight: primaryHeight).origin
        )

        cancelButton.target = self
        cancelButton.action = #selector(cancelPressed)
        doneButton.target = self
        doneButton.action = #selector(donePressed)
    }

    /// 세 창을 화면에 띄운다. 안내 창이 키 입력을 받는다. Return은 "완료", Esc는 "취소"다.
    func show() {
        portraitWindow.orderFrontRegardless()
        stripWindow.orderFrontRegardless()
        controlWindow.orderFrontRegardless()
        controlWindow.makeKey()
    }

    /// 모서리가 둥근 사각형 모양의 가림 그림을 만든다.
    ///
    /// 그림은 모서리만 담은 작은 크기다. 가운데가 늘어나므로 창의 크기와 무관하게 쓸 수 있다.
    ///
    /// - Parameter radius: 모서리 반지름(포인트)
    /// - Returns: 가림 그림
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    /// 맞추기를 취소한다. 창을 닫고 `onFinish`에 nil을 넘긴다.
    func cancel() {
        finish(with: nil)
    }

    /// "완료"를 누르면 불린다. 지금의 선 위치를 전역 좌표로 바꿔 넘긴다.
    @objc private func donePressed() {
        finish(with: (stripView.lines[0] + main.minY, stripView.lines[1] + main.minY))
    }

    /// "취소"를 누르면 불린다.
    @objc private func cancelPressed() {
        finish(with: nil)
    }

    /// 창을 닫고 결과를 알린다. 결과는 한 번만 알린다.
    ///
    /// - Parameter anchors: 메인 화면 위 두 선의 y 좌표. 취소했으면 nil
    private func finish(with anchors: (CGFloat, CGFloat)?) {
        portraitWindow.orderOut(nil)
        stripWindow.orderOut(nil)
        controlWindow.orderOut(nil)
        let handler = onFinish
        onFinish = nil
        handler?(anchors)
    }
}

/// 제목 막대가 없어도 키 입력을 받을 수 있는 패널. Return과 Esc로 버튼을 누르는 데 필요하다.
private final class KeyablePanel: NSPanel {
    /// 제목 막대가 없는 창은 기본으로 키 창이 되지 못한다. 될 수 있게 한다.
    override var canBecomeKey: Bool { true }
}

/// 위치 맞추기의 선에 쓰는 색과 그리기 함수 모음.
private enum CalibrationStyle {
    /// 선의 색. 첫째 선과 둘째 선을 구분한다.
    static let colors: [NSColor] = [.systemYellow, .systemCyan]
    /// 번호를 적는 동그라미의 반지름(포인트)
    static let badgeRadius: CGFloat = 14

    /// 가로선 하나와 번호 동그라미를 그린다. 어두운 테두리를 먼저 그려 밝은 배경에서도 보이게 한다.
    ///
    /// - Parameters:
    ///   - index: 선의 번호. 0이 첫째 선이다
    ///   - y: 선의 y 좌표
    ///   - startX: 선이 시작하는 x 좌표. 화면의 변이다
    ///   - endX: 선이 끝나는 x 좌표. 번호 동그라미가 놓인다
    ///   - thickness: 선의 굵기(포인트)
    static func drawLine(index: Int, y: CGFloat, startX: CGFloat, endX: CGFloat, thickness: CGFloat) {
        let path = NSBezierPath()
        path.move(to: CGPoint(x: startX, y: y))
        path.line(to: CGPoint(x: endX, y: y))
        NSColor.black.withAlphaComponent(0.7).setStroke()
        path.lineWidth = thickness + 3
        path.stroke()
        colors[index].setStroke()
        path.lineWidth = thickness
        path.stroke()

        let badge = CGRect(
            x: endX - badgeRadius,
            y: y - badgeRadius,
            width: badgeRadius * 2,
            height: badgeRadius * 2
        )
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(ovalIn: badge.insetBy(dx: -2, dy: -2)).fill()
        colors[index].setFill()
        NSBezierPath(ovalIn: badge).fill()

        let label = NSAttributedString(
            string: "\(index + 1)",
            attributes: [
                .font: NSFont.boldSystemFont(ofSize: 16),
                .foregroundColor: NSColor.black,
            ]
        )
        let size = label.size()
        label.draw(at: CGPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2))
    }
}

/// 메인 화면의 가장자리 띠. 끌 수 있는 가로선 두 개를 그린다.
private final class CalibrationStripView: NSView {
    /// 선을 잡을 수 있는 거리(포인트). 선에서 이 거리 안을 누르면 그 선을 끈다.
    private static let grabDistance: CGFloat = 18
    /// 두 선 사이의 최소 간격(포인트). 간격이 너무 좁으면 크기 비율의 오차가 커진다.
    private static let minimumGap: CGFloat = 60

    /// 두 선의 y 좌표. 뷰의 위쪽 끝이 0이다. 첫째 선이 항상 위에 있다.
    private(set) var lines: [CGFloat]
    /// 선이 뷰의 오른쪽 끝에서 시작하는지 여부. 거짓이면 왼쪽 끝에서 시작한다.
    private let startsAtRightEdge: Bool
    /// 지금 끌고 있는 선의 번호. 끌고 있지 않으면 nil이다.
    private var draggedIndex: Int?

    /// 띠를 만든다.
    ///
    /// - Parameters:
    ///   - frame: 뷰의 영역
    ///   - lines: 두 선의 처음 y 좌표
    ///   - startsAtRightEdge: 선이 오른쪽 끝에서 시작하는지 여부
    init(frame: CGRect, lines: [CGFloat], startsAtRightEdge: Bool) {
        self.lines = lines
        self.startsAtRightEdge = startsAtRightEdge
        super.init(frame: frame)
        // 처음 자리가 화면 밖이거나 서로 너무 가까우면 화면 안쪽으로 벌려 놓는다.
        self.lines[0] = min(max(lines[0], 0), bounds.height - 1 - Self.minimumGap)
        self.lines[1] = min(max(lines[1], self.lines[0] + Self.minimumGap), bounds.height - 1)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// y 좌표가 위에서 아래로 커지게 한다. Core Graphics 전역 좌표와 방향이 같다.
    override var isFlipped: Bool { true }

    /// 앱이 앞에 나와 있지 않을 때의 첫 클릭도 선을 잡는 데 쓴다.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    /// 띠의 바탕과 두 선을 그린다.
    override func draw(_ dirtyRect: NSRect) {
        // 어두운 바탕을 깔아 선을 끌 수 있는 자리임을 보인다.
        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()
        let startX = startsAtRightEdge ? bounds.maxX : bounds.minX
        let endX =
            startsAtRightEdge
            ? bounds.minX + CalibrationStyle.badgeRadius + 8
            : bounds.maxX - CalibrationStyle.badgeRadius - 8
        for (index, y) in lines.enumerated() {
            CalibrationStyle.drawLine(index: index, y: y, startX: startX, endX: endX, thickness: 3)
        }
    }

    /// 누른 자리에서 가장 가까운 선을 잡는다.
    override func mouseDown(with event: NSEvent) {
        let y = convert(event.locationInWindow, from: nil).y
        let distances = lines.map { abs($0 - y) }
        guard let nearest = distances.indices.min(by: { distances[$0] < distances[$1] }),
            distances[nearest] <= Self.grabDistance
        else {
            draggedIndex = nil
            return
        }
        draggedIndex = nearest
    }

    /// 잡은 선을 커서의 높이로 옮긴다. 두 선의 순서와 최소 간격을 지킨다.
    override func mouseDragged(with event: NSEvent) {
        guard let index = draggedIndex else {
            return
        }
        let y = convert(event.locationInWindow, from: nil).y
        if index == 0 {
            lines[0] = min(max(y, 0), lines[1] - Self.minimumGap)
        } else {
            lines[1] = max(min(y, bounds.height - 1), lines[0] + Self.minimumGap)
        }
        needsDisplay = true
    }

    /// 선을 놓는다.
    override func mouseUp(with event: NSEvent) {
        draggedIndex = nil
    }
}

/// 세로 화면을 덮는 투명한 뷰. 움직이지 않는 가로선 두 개를 그린다.
private final class CalibrationPortraitView: NSView {
    /// 선이 차지하는 폭의 비율. 화면의 변에서 이만큼 안쪽까지 그린다.
    private static let lineExtent: CGFloat = 0.7

    /// 두 선의 y 좌표. 뷰의 위쪽 끝이 0이다.
    private let lines: [CGFloat]
    /// 선이 뷰의 오른쪽 끝에서 시작하는지 여부. 거짓이면 왼쪽 끝에서 시작한다.
    private let startsAtRightEdge: Bool

    /// 뷰를 만든다.
    ///
    /// - Parameters:
    ///   - frame: 뷰의 영역
    ///   - lines: 두 선의 y 좌표
    ///   - startsAtRightEdge: 선이 오른쪽 끝에서 시작하는지 여부
    init(frame: CGRect, lines: [CGFloat], startsAtRightEdge: Bool) {
        self.lines = lines
        self.startsAtRightEdge = startsAtRightEdge
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// y 좌표가 위에서 아래로 커지게 한다. Core Graphics 전역 좌표와 방향이 같다.
    override var isFlipped: Bool { true }

    /// 두 선을 그린다. 바탕은 투명하게 둔다.
    override func draw(_ dirtyRect: NSRect) {
        let startX = startsAtRightEdge ? bounds.maxX : bounds.minX
        let endX =
            startsAtRightEdge
            ? bounds.maxX - bounds.width * Self.lineExtent
            : bounds.minX + bounds.width * Self.lineExtent
        for (index, y) in lines.enumerated() {
            // 아이패드는 포인트가 촘촘해서 같은 굵기가 더 가늘게 보인다. 조금 굵게 그린다.
            CalibrationStyle.drawLine(index: index, y: y, startX: startX, endX: endX, thickness: 5)
        }
    }
}
