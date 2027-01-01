import AppKit

import PivotCore

extension RotationDirection {
    /// 설정 창에 보일 이름
    var displayName: String {
        switch self {
        case .clockwise:
            return "시계 방향 90도"
        case .counterclockwise:
            return "반시계 방향 90도"
        }
    }
}

/// 메뉴의 "설정…"이 띄우는 설정 창.
///
/// 세로 모드 스위치, 회전 방향 선택, 커서 속도 슬라이더, 이전 상태 복원 체크박스,
/// 업데이트 자동 확인 체크박스, 종료 버튼을 담는다.
/// 업데이트 자동 확인이 꺼져 있으면 "최신 버전 확인" 버튼, 확인 결과, "업데이트 시작" 버튼도 보인다.
/// 커서 높이 맞춤 체크박스와 "위치 맞추기…" 버튼은 모니터와 아이패드 사이에서 커서의 높이를 맞추는 데 쓴다.
/// 메뉴바가 좁은 화면에서는 macOS가 메뉴바 아이콘을 화면 밖에 둔다.
/// 이 창은 어느 화면에서든 같은 조작을 할 수 있게 한다.
@MainActor
final class SettingsPanel: NSObject {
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
    /// 커서 높이 맞춤 체크박스를 누르면 불린다. 인자는 새 설정값이다.
    var onChangeCursorAlignmentEnabled: ((Bool) -> Void)?
    /// "위치 맞추기…" 버튼을 누르면 불린다.
    var onCalibrate: (() -> Void)?
    /// 업데이트 자동 확인 체크박스를 누르면 불린다. 인자는 새 설정값이다.
    var onChangeAutomaticUpdateChecks: ((Bool) -> Void)?
    /// "최신 버전 확인" 버튼을 누르면 불린다.
    var onCheckLatestVersion: (() -> Void)?
    /// "업데이트 시작" 버튼을 누르면 불린다.
    var onStartUpdate: (() -> Void)?

    /// 설정 창. 닫아도 해제하지 않고 다시 보일 때 재사용한다.
    private let window: NSWindow
    /// 세로 모드를 켜고 끄는 스위치
    private let pivotSwitch = NSSwitch()
    /// 회전 방향을 고르는 컨트롤. 칸의 순서는 `RotationDirection.allCases`와 같다.
    private let directionControl: NSSegmentedControl
    /// 세로 화면의 커서 이동 배율을 고르는 슬라이더. 1배에서 4배까지 움직이고, 값은 0.25 단위로 맞춘다.
    private let gainSlider = NSSlider(value: 1, minValue: 1, maxValue: 4, target: nil, action: nil)
    /// 슬라이더 옆에 현재 배율을 보이는 글자
    private let gainLabel = NSTextField(labelWithString: "")
    /// 커서 이동 배율을 화면 크기에 맞춰 자동으로 정할지 고르는 체크박스
    private let autoGainCheckbox = NSButton(checkboxWithTitle: "자동", target: nil, action: nil)
    /// 모니터와 아이패드 사이에서 커서의 높이를 맞출지 고르는 체크박스
    private let alignCheckbox = NSButton(
        checkboxWithTitle: "모니터와 커서 높이 맞춤",
        target: nil,
        action: nil
    )
    /// 아이패드가 모니터 옆 어느 높이에 놓였는지 화면의 선으로 맞추는 화면을 띄우는 버튼
    private let calibrateButton = NSButton(title: "위치 맞추기…", target: nil, action: nil)
    /// 버튼 옆에 위치를 맞춘 적이 있는지 보이는 글자
    private let calibrationLabel = NSTextField(labelWithString: "")
    /// 실행할 때 세로 모드의 이전 상태를 되살릴지 고르는 체크박스
    private let restoreCheckbox = NSButton(
        checkboxWithTitle: "실행할 때 이전 상태로 시작",
        target: nil,
        action: nil
    )
    /// 새 버전을 자동으로 확인할지 고르는 체크박스
    private let updateCheckbox = NSButton(
        checkboxWithTitle: "자동으로 업데이트 확인",
        target: nil,
        action: nil
    )
    /// 새 버전이 있는지 확인만 하는 버튼. 자동 확인이 꺼져 있을 때만 보인다.
    private let checkVersionButton = NSButton(title: "최신 버전 확인", target: nil, action: nil)
    /// 확인 결과를 보이는 글자. 자동 확인이 꺼져 있을 때만 보인다.
    private let updateStatusLabel = NSTextField(labelWithString: "")
    /// 찾은 새 버전을 설치하는 버튼. 자동 확인이 꺼져 있을 때만 보이고, 새 버전을 찾았을 때만 켜진다.
    private let startUpdateButton = NSButton(title: "업데이트 시작", target: nil, action: nil)
    /// "업데이트 시작" 버튼이 놓인 격자의 행. 자동 확인이 켜져 있으면 이 행을 감춘다.
    private var startUpdateRow: NSGridRow?

    /// 설정 창을 만든다. 화면에는 `show()`를 부를 때 나타난다.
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

        window.title = "Sidecar Pivot 설정"
        // 창을 닫아도 앱은 메뉴바에 남는다. 창 객체는 다시 쓰기 위해 유지한다.
        window.isReleasedWhenClosed = false

        pivotSwitch.target = self
        pivotSwitch.action = #selector(pivotSwitchChanged)
        directionControl.target = self
        directionControl.action = #selector(directionChanged)
        gainSlider.target = self
        gainSlider.action = #selector(gainChanged)
        gainSlider.widthAnchor.constraint(equalToConstant: 180).isActive = true
        // 배율 글자의 폭을 고정한다. 값이 바뀔 때 창 안의 배치가 흔들리지 않는다.
        gainLabel.widthAnchor.constraint(equalToConstant: 52).isActive = true
        autoGainCheckbox.target = self
        autoGainCheckbox.action = #selector(autoGainChanged)
        let gainRow = NSStackView(views: [gainSlider, gainLabel, autoGainCheckbox])
        gainRow.spacing = 8
        alignCheckbox.target = self
        alignCheckbox.action = #selector(alignChanged)
        calibrateButton.target = self
        calibrateButton.action = #selector(calibratePressed)
        calibrationLabel.textColor = .secondaryLabelColor
        let offsetRow = NSStackView(views: [calibrateButton, calibrationLabel])
        offsetRow.spacing = 8
        restoreCheckbox.target = self
        restoreCheckbox.action = #selector(restoreChanged)
        updateCheckbox.target = self
        updateCheckbox.action = #selector(updateCheckChanged)
        checkVersionButton.target = self
        checkVersionButton.action = #selector(checkVersionPressed)
        startUpdateButton.target = self
        startUpdateButton.action = #selector(startUpdatePressed)
        updateStatusLabel.textColor = .secondaryLabelColor
        // 결과 글자의 폭을 가장 긴 글자에 맞춰 고정한다. 글자가 바뀔 때 창의 폭이 흔들리지 않는다.
        updateStatusLabel.widthAnchor.constraint(equalToConstant: 200).isActive = true
        let updateRow = NSStackView(views: [updateCheckbox, checkVersionButton, updateStatusLabel])
        updateRow.spacing = 8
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
            [NSGridCell.emptyContentView, alignCheckbox],
            [NSTextField(labelWithString: "아이패드 위치"), offsetRow],
            [NSGridCell.emptyContentView, restoreCheckbox],
            [NSGridCell.emptyContentView, updateRow],
            [NSGridCell.emptyContentView, startUpdateButton],
            [NSGridCell.emptyContentView, quitButton],
        ])
        startUpdateRow = grid.cell(for: startUpdateButton)?.row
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

    /// 설정 창을 커서가 있는 화면의 가운데에 띄운다.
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
    ///   - cursorGain: 지금 적용 중인 세로 화면의 커서 이동 배율. 자동이면 계산된 값이다
    ///   - isCursorGainAutomatic: 배율을 화면 크기에 맞춰 자동으로 정하는지 여부
    ///   - isCursorAlignmentEnabled: 모니터와 아이패드 사이에서 커서의 높이를 맞추는지 여부
    ///   - canCalibrate: 위치 맞추기를 시작할 수 있는지 여부. 세로 모드가 켜져 있어야 한다
    ///   - isCalibrated: 사용자가 아이패드의 위치를 맞춘 적이 있는지 여부
    ///   - restoreOnLaunch: 실행할 때 이전 상태로 시작할지 여부
    ///   - automaticallyChecksForUpdates: 새 버전을 자동으로 확인하는지 여부
    ///   - updateStatusMessage: 새 버전 확인의 결과 글자. 아직 확인하지 않았으면 빈 글자다
    ///   - canStartUpdate: 지금 설치를 시작할 수 있는지 여부
    func update(
        isRunning: Bool,
        isBusy: Bool,
        direction: RotationDirection,
        cursorGain: Double,
        isCursorGainAutomatic: Bool,
        isCursorAlignmentEnabled: Bool,
        canCalibrate: Bool,
        isCalibrated: Bool,
        restoreOnLaunch: Bool,
        automaticallyChecksForUpdates: Bool,
        updateStatusMessage: String,
        canStartUpdate: Bool
    ) {
        pivotSwitch.isEnabled = !isBusy
        // 작업 중에는 사용자가 누른 상태를 그대로 둔다. 끝난 뒤에 실제 결과로 맞춘다.
        if !isBusy {
            pivotSwitch.state = isRunning ? .on : .off
        }
        directionControl.selectedSegment = RotationDirection.allCases.firstIndex(of: direction) ?? 0
        gainSlider.doubleValue = cursorGain
        gainLabel.stringValue = String(format: "%.2f배", cursorGain)
        autoGainCheckbox.state = isCursorGainAutomatic ? .on : .off
        alignCheckbox.state = isCursorAlignmentEnabled ? .on : .off
        calibrateButton.isEnabled = canCalibrate
        // 맞춘 적이 없으면 두 화면의 아래쪽 끝이 맞는다고 보고 계산한다.
        calibrationLabel.stringValue = isCalibrated ? "맞춤 완료" : "기본값: 아래쪽 끝 맞춤"
        restoreCheckbox.state = restoreOnLaunch ? .on : .off
        updateCheckbox.state = automaticallyChecksForUpdates ? .on : .off
        updateStatusLabel.stringValue = updateStatusMessage
        startUpdateButton.isEnabled = canStartUpdate
        // 직접 확인하는 버튼과 결과, 설치 버튼은 자동 확인이 꺼져 있을 때만 보인다.
        let showsManualUpdate = !automaticallyChecksForUpdates
        if checkVersionButton.isHidden == showsManualUpdate {
            checkVersionButton.isHidden = !showsManualUpdate
            updateStatusLabel.isHidden = !showsManualUpdate
            startUpdateRow?.isHidden = !showsManualUpdate
            // 보이는 컨트롤이 바뀌었으므로 창 크기를 내용에 다시 맞춘다.
            if let content = window.contentView {
                window.setContentSize(content.fittingSize)
            }
        }
    }

    /// 세로 모드 스위치를 누르면 불린다.
    @objc private func pivotSwitchChanged() {
        onTogglePivot?()
    }

    /// 커서 속도의 "자동" 체크박스를 누르면 불린다.
    @objc private func autoGainChanged() {
        onChangeCursorGainAutomatic?(autoGainCheckbox.state == .on)
    }

    /// 커서 높이 맞춤 체크박스를 누르면 불린다.
    @objc private func alignChanged() {
        onChangeCursorAlignmentEnabled?(alignCheckbox.state == .on)
    }

    /// "위치 맞추기…" 버튼을 누르면 불린다.
    @objc private func calibratePressed() {
        onCalibrate?()
    }

    /// 이전 상태 복원 체크박스를 누르면 불린다.
    @objc private func restoreChanged() {
        onChangeRestoreOnLaunch?(restoreCheckbox.state == .on)
    }

    /// 업데이트 자동 확인 체크박스를 누르면 불린다.
    @objc private func updateCheckChanged() {
        onChangeAutomaticUpdateChecks?(updateCheckbox.state == .on)
    }

    /// "최신 버전 확인" 버튼을 누르면 불린다.
    @objc private func checkVersionPressed() {
        onCheckLatestVersion?()
    }

    /// "업데이트 시작" 버튼을 누르면 불린다.
    @objc private func startUpdatePressed() {
        onStartUpdate?()
    }

    /// 커서 속도 슬라이더를 움직이면 불린다. 값을 0.25 단위로 맞춰 넘긴다.
    @objc private func gainChanged() {
        onChangeCursorGain?((gainSlider.doubleValue * 4).rounded() / 4)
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
