import AppKit

import PivotCore

extension RotationDirection {
    /// 메뉴와 제어 창에 보일 이름
    var displayName: String {
        switch self {
        case .clockwise:
            return "시계 방향 90도"
        case .counterclockwise:
            return "반시계 방향 90도"
        }
    }
}

/// 앱을 실행하면 보이는 제어 창.
///
/// 세로 모드 스위치, 회전 방향 선택, 커서 속도 슬라이더, 이전 상태 복원 체크박스, 종료 버튼을 담는다.
/// 메뉴바가 좁은 화면에서는 macOS가 메뉴바 아이콘을 화면 밖에 둔다.
/// 이 창은 어느 화면에서든 같은 조작을 할 수 있게 한다.
@MainActor
final class ControlPanel: NSObject {
    /// 세로 모드 스위치를 누르면 불린다.
    var onTogglePivot: (() -> Void)?
    /// 회전 방향을 고르면 불린다. 인자는 고른 방향이다.
    var onSelectDirection: ((RotationDirection) -> Void)?
    /// 커서 속도 슬라이더를 움직이면 불린다. 인자는 새 이동 배율이다.
    var onChangeCursorGain: ((Double) -> Void)?
    /// 커서 속도의 "자동" 체크박스를 누르면 불린다. 인자는 새 설정값이다.
    var onChangeCursorGainAutomatic: ((Bool) -> Void)?
    /// 이전 상태 복원 체크박스를 누르면 불린다. 인자는 새 설정값이다.
    var onChangeRestoreOnLaunch: ((Bool) -> Void)?

    /// 제어 창. 닫아도 해제하지 않고 다시 보일 때 재사용한다.
    private let window: NSWindow
    /// 세로 모드를 켜고 끄는 스위치
    private let pivotSwitch = NSSwitch()
    /// 회전 방향을 고르는 컨트롤. 칸의 순서는 `RotationDirection.allCases`와 같다.
    private let directionControl: NSSegmentedControl
    /// 세로 화면의 커서 이동 배율을 고르는 슬라이더. 1배에서 4배까지 0.25 단위로 움직인다.
    private let gainSlider = NSSlider(value: 1, minValue: 1, maxValue: 4, target: nil, action: nil)
    /// 슬라이더 옆에 현재 배율을 보이는 글자
    private let gainLabel = NSTextField(labelWithString: "")
    /// 커서 이동 배율을 화면 크기에 맞춰 자동으로 정할지 고르는 체크박스
    private let autoGainCheckbox = NSButton(checkboxWithTitle: "자동", target: nil, action: nil)
    /// 실행할 때 세로 모드의 이전 상태를 되살릴지 고르는 체크박스
    private let restoreCheckbox = NSButton(
        checkboxWithTitle: "실행할 때 이전 상태로 시작",
        target: nil,
        action: nil
    )

    /// 제어 창을 만든다. 화면에는 `show()`를 부를 때 나타난다.
    override init() {
        window = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        directionControl = NSSegmentedControl(
            labels: RotationDirection.allCases.map(\.displayName),
            trackingMode: .selectOne,
            target: nil,
            action: nil
        )
        super.init()

        // 창 제목에 버전을 붙인다. 실행 중인 앱이 어느 빌드인지 바로 알 수 있다.
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        window.title = ["Sidecar Pivot", version].compactMap { $0 }.joined(separator: " ")
        // 창을 닫아도 앱은 메뉴바에 남는다. 창 객체는 다시 쓰기 위해 유지한다.
        window.isReleasedWhenClosed = false

        pivotSwitch.target = self
        pivotSwitch.action = #selector(pivotSwitchChanged)
        directionControl.target = self
        directionControl.action = #selector(directionChanged)
        gainSlider.target = self
        gainSlider.action = #selector(gainChanged)
        // 눈금 13개는 1배부터 4배까지 0.25 간격이다. 슬라이더는 눈금 위에만 멈춘다.
        gainSlider.numberOfTickMarks = 13
        gainSlider.allowsTickMarkValuesOnly = true
        gainSlider.widthAnchor.constraint(equalToConstant: 180).isActive = true
        // 배율 글자의 폭을 고정한다. 값이 바뀔 때 창 안의 배치가 흔들리지 않는다.
        gainLabel.widthAnchor.constraint(equalToConstant: 52).isActive = true
        autoGainCheckbox.target = self
        autoGainCheckbox.action = #selector(autoGainChanged)
        let gainRow = NSStackView(views: [gainSlider, gainLabel, autoGainCheckbox])
        gainRow.spacing = 8
        restoreCheckbox.target = self
        restoreCheckbox.action = #selector(restoreChanged)
        // target이 nil이면 동작이 응답 체인을 따라 NSApplication까지 올라간다.
        let quitButton = NSButton(
            title: "종료",
            target: nil,
            action: #selector(NSApplication.terminate(_:))
        )

        // 왼쪽 열에 이름, 오른쪽 열에 컨트롤을 둔다.
        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "세로 모드"), pivotSwitch],
            [NSTextField(labelWithString: "회전 방향"), directionControl],
            [NSTextField(labelWithString: "커서 속도"), gainRow],
            [NSGridCell.emptyContentView, restoreCheckbox],
            [NSGridCell.emptyContentView, quitButton],
        ])
        grid.rowSpacing = 14
        grid.columnSpacing = 12
        grid.yPlacement = .center
        grid.column(at: 0).xPlacement = .trailing
        grid.translatesAutoresizingMaskIntoConstraints = false

        // 격자 둘레에 여백을 두고 창 크기를 내용에 맞춘다.
        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
        ])
        window.contentView = content
        window.setContentSize(content.fittingSize)
    }

    /// 제어 창을 커서가 있는 화면의 가운데에 띄운다.
    func show() {
        // 커서가 있는 화면은 사용자가 지금 보고 있는 화면일 가능성이 높다.
        let cursor = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            window.setFrameOrigin(
                NSPoint(
                    x: area.midX - window.frame.width / 2,
                    y: area.midY - window.frame.height / 2
                )
            )
        }
        // 메뉴바 앱은 평소에 비활성 상태다. 활성화해야 창이 다른 앱의 창 앞에 나온다.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// 컨트롤의 표시를 현재 상태에 맞춘다.
    ///
    /// - Parameters:
    ///   - isRunning: 세로 모드가 켜져 있는지 여부
    ///   - isBusy: 켜거나 끄는 작업이 진행 중인지 여부
    ///   - direction: 현재 회전 방향
    ///   - cursorGain: 지금 적용 중인 세로 화면의 커서 이동 배율
    ///   - isCursorGainAutomatic: 배율을 화면 크기에 맞춰 자동으로 정하는지 여부
    ///   - restoreOnLaunch: 실행할 때 이전 상태로 시작할지 여부
    func update(
        isRunning: Bool,
        isBusy: Bool,
        direction: RotationDirection,
        cursorGain: Double,
        isCursorGainAutomatic: Bool,
        restoreOnLaunch: Bool
    ) {
        pivotSwitch.isEnabled = !isBusy
        // 작업 중에는 사용자가 누른 상태를 그대로 둔다. 끝난 뒤에 실제 결과로 맞춘다.
        if !isBusy {
            pivotSwitch.state = isRunning ? .on : .off
        }
        directionControl.selectedSegment = RotationDirection.allCases.firstIndex(of: direction) ?? 0
        gainSlider.doubleValue = cursorGain
        // 자동일 때는 슬라이더로 값을 바꿀 수 없다. 계산된 배율은 옆의 글자로 보인다.
        gainSlider.isEnabled = !isCursorGainAutomatic
        gainLabel.stringValue = String(format: "%.2f배", cursorGain)
        autoGainCheckbox.state = isCursorGainAutomatic ? .on : .off
        restoreCheckbox.state = restoreOnLaunch ? .on : .off
    }

    /// 세로 모드 스위치를 누르면 불린다.
    @objc private func pivotSwitchChanged() {
        onTogglePivot?()
    }

    /// 커서 속도의 "자동" 체크박스를 누르면 불린다.
    @objc private func autoGainChanged() {
        onChangeCursorGainAutomatic?(autoGainCheckbox.state == .on)
    }

    /// 이전 상태 복원 체크박스를 누르면 불린다.
    @objc private func restoreChanged() {
        onChangeRestoreOnLaunch?(restoreCheckbox.state == .on)
    }

    /// 커서 속도 슬라이더를 움직이면 불린다.
    @objc private func gainChanged() {
        onChangeCursorGain?(gainSlider.doubleValue)
    }

    /// 회전 방향 컨트롤에서 칸을 고르면 불린다.
    @objc private func directionChanged() {
        let index = directionControl.selectedSegment
        guard RotationDirection.allCases.indices.contains(index) else {
            return
        }
        onSelectDirection?(RotationDirection.allCases[index])
    }
}
