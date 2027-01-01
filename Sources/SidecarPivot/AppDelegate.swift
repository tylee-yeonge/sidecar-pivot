import AppKit

import PivotCore

/// 메뉴바 항목과 제어 창을 만들고, 두 곳의 조작을 세션에 전달한다.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// 회전 방향 설정을 저장하는 `UserDefaults` 키
    private static let directionKey = "rotationDirection"
    /// 세로 화면의 커서 이동 배율을 저장하는 `UserDefaults` 키
    private static let cursorGainKey = "cursorGain"
    /// 커서 이동 배율을 자동으로 정할지 여부를 저장하는 `UserDefaults` 키
    private static let cursorGainAutomaticKey = "cursorGainAutomatic"
    /// 실행할 때 이전 상태로 시작할지 여부를 저장하는 `UserDefaults` 키
    private static let restoreOnLaunchKey = "restoreOnLaunch"
    /// 사용자가 마지막으로 정한 세로 모드의 켜짐 여부를 저장하는 `UserDefaults` 키
    private static let pivotEnabledKey = "pivotEnabled"

    /// 세로 모드 전환을 시작한 주체. 실패했을 때의 안내와 상태 저장 여부가 달라진다.
    private enum SwitchOrigin {
        /// 사용자가 스위치나 메뉴로 직접 조작했다.
        case user
        /// 실행 인자 `--enable`로 요청했다.
        case launchArgument
        /// 실행할 때 저장된 이전 상태를 되살린다.
        case restore
    }

    /// 세로 모드 세션
    private let session = PivotSession()
    /// 메뉴바 항목. 참조를 놓으면 메뉴바에서 사라진다.
    private var statusItem: NSStatusItem?
    /// 앱을 실행하거나 다시 실행하면 보이는 제어 창
    private let controlPanel = ControlPanel()
    /// "세로 모드" 메뉴 항목. 체크 표시로 켜짐 상태를 보인다.
    private let pivotItem = NSMenuItem(title: "세로 모드", action: nil, keyEquivalent: "")
    /// 회전 방향 메뉴 항목. 방향마다 하나씩 있고, 선택된 방향에 체크 표시가 붙는다.
    private var directionItems: [RotationDirection: NSMenuItem] = [:]
    /// 켜거나 끄는 작업이 진행 중인지 여부. 진행 중에는 토글을 막는다.
    private var isBusy = false

    /// 저장된 회전 방향. 저장된 값이 없으면 시계 방향이다.
    private var direction: RotationDirection {
        get {
            UserDefaults.standard.string(forKey: Self.directionKey)
                .flatMap(RotationDirection.init(rawValue:)) ?? .clockwise
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Self.directionKey) }
    }

    /// 저장된 커서 이동 배율. 저장된 값이 없으면 1이고, 이때는 커서를 보정하지 않는다.
    private var cursorGain: Double {
        get { max(1, UserDefaults.standard.double(forKey: Self.cursorGainKey)) }
        set { UserDefaults.standard.set(newValue, forKey: Self.cursorGainKey) }
    }

    /// 커서 이동 배율을 화면 크기에 맞춰 자동으로 정할지 여부. 저장된 값이 없으면 true다.
    private var isCursorGainAutomatic: Bool {
        get { UserDefaults.standard.object(forKey: Self.cursorGainAutomaticKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.cursorGainAutomaticKey) }
    }

    /// 지금 적용할 커서 이동 배율.
    ///
    /// 자동이면 메인 화면과 아이패드의 포인트 밀도로 계산한다. 아니면 슬라이더로 정한 값을 쓴다.
    private var effectiveCursorGain: Double {
        guard isCursorGainAutomatic else {
            return cursorGain
        }
        return Double(
            PivotGeometry.automaticCursorGain(
                referencePointsPerMillimeter: DisplayControl.mainPointsPerMillimeter()
            )
        )
    }

    /// 실행할 때 이전 상태로 시작할지 여부. 저장된 값이 없으면 true다.
    private var restoreOnLaunch: Bool {
        get { UserDefaults.standard.object(forKey: Self.restoreOnLaunchKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.restoreOnLaunchKey) }
    }

    /// 사용자가 마지막으로 정한 세로 모드의 켜짐 여부. 저장된 값이 없으면 false다.
    private var wasPivotEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Self.pivotEnabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.pivotEnabledKey) }
    }

    /// 앱이 시작되면 메뉴바 항목을 만들고, 저장된 상태에 따라 세로 모드를 켜거나 제어 창을 띄운다.
    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "rectangle.portrait.rotate",
            accessibilityDescription: "Sidecar Pivot"
        )

        pivotItem.target = self
        pivotItem.action = #selector(togglePivot)

        let menu = NSMenu()
        // 항목의 활성 상태를 직접 관리한다. 켜고 끄는 도중에 토글을 막기 위해서다.
        menu.autoenablesItems = false
        menu.addItem(pivotItem)
        menu.addItem(makeDirectionItem())
        menu.addItem(.separator())
        menu.addItem(
            NSMenuItem(
                title: "종료",
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
        )
        item.menu = menu
        statusItem = item

        controlPanel.onTogglePivot = { [weak self] in
            self?.togglePivot()
        }
        controlPanel.onSelectDirection = { [weak self] selected in
            self?.applyDirection(selected)
        }
        controlPanel.onChangeCursorGain = { [weak self] gain in
            self?.applyCursorGain(gain)
        }
        controlPanel.onChangeCursorGainAutomatic = { [weak self] isOn in
            self?.applyCursorGainAutomatic(isOn)
        }
        controlPanel.onChangeRestoreOnLaunch = { [weak self] isOn in
            self?.restoreOnLaunch = isOn
        }

        // Sidecar 연결이 끊기는 등 세션이 스스로 꺼지면 표시를 맞춘다.
        session.onStopped = { [weak self] in
            self?.refreshControls()
        }
        refreshControls()

        switch LaunchPolicy.action(
            enableRequested: CommandLine.arguments.contains("--enable"),
            restoreOnLaunch: restoreOnLaunch,
            wasEnabled: wasPivotEnabled
        ) {
        case .startRequested:
            switchPivot(origin: .launchArgument)
        case .startRestored:
            pivotLog.notice("restoring previous state")
            switchPivot(origin: .restore)
        case .showControlPanel:
            // 메뉴바 아이콘이 가려진 화면에서도 앱이 떴음을 알 수 있게 제어 창을 띄운다.
            controlPanel.show()
        }
    }

    /// 실행 중인 앱을 다시 실행하면 불린다. 제어 창을 다시 띄운다.
    ///
    /// 제어 창을 닫은 뒤에도 이 경로로 어느 화면에서든 조작할 수 있다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        pivotLog.notice("control panel shown on reopen")
        controlPanel.show()
        return false
    }

    /// "회전 방향" 메뉴 항목을 만든다. 하위 메뉴에 방향별 항목을 둔다.
    ///
    /// - Returns: 하위 메뉴가 붙은 메뉴 항목
    private func makeDirectionItem() -> NSMenuItem {
        let submenu = NSMenu()
        for option in RotationDirection.allCases {
            let item = NSMenuItem(
                title: option.displayName,
                action: #selector(selectDirection(_:)),
                keyEquivalent: ""
            )
            item.target = self
            // 어느 방향의 항목인지 원시값으로 기억해 둔다.
            item.representedObject = option.rawValue
            submenu.addItem(item)
            directionItems[option] = item
        }
        let root = NSMenuItem(title: "회전 방향", action: nil, keyEquivalent: "")
        root.submenu = submenu
        return root
    }

    /// 세로 모드를 켜거나 끈다. 스위치나 메뉴로 직접 조작했을 때 불린다.
    @objc private func togglePivot() {
        switchPivot(origin: .user)
    }

    /// 세로 모드를 켜거나 끈다.
    ///
    /// - Parameter origin: 전환을 시작한 주체
    private func switchPivot(origin: SwitchOrigin) {
        guard !isBusy else {
            return
        }
        isBusy = true
        refreshControls()
        Task {
            if session.isRunning {
                await session.stop()
            } else {
                do {
                    try await session.start(
                        direction: direction,
                        cursorGain: CGFloat(effectiveCursorGain),
                        // 실행 인자 --no-capture는 캡처 없이 배치와 출력 창만 확인할 때 쓴다.
                        captureEnabled: !CommandLine.arguments.contains("--no-capture")
                    )
                } catch {
                    if case PivotError.sidecarNotFound = error, origin == .restore {
                        // 이전 상태를 되살리는 중에 Sidecar가 없으면 오류 창을 띄우지 않는다.
                        pivotLog.notice("restore skipped: sidecar not connected")
                    } else {
                        showError(error)
                    }
                    // 복원에 실패하면 화면에 아무것도 남지 않는다. 제어 창을 띄워 앱이 떴음을 알린다.
                    if origin == .restore {
                        controlPanel.show()
                    }
                }
            }
            // 직접 조작한 결과만 저장한다. 복원이 실패해도 저장된 상태는 그대로 두어 다음 실행에서 다시 시도한다.
            if origin == .user {
                wasPivotEnabled = session.isRunning
            }
            isBusy = false
            refreshControls()
        }
    }

    /// 메뉴에서 회전 방향을 고르면 불린다.
    ///
    /// - Parameter sender: 선택된 메뉴 항목
    @objc private func selectDirection(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
            let selected = RotationDirection(rawValue: rawValue)
        else {
            return
        }
        applyDirection(selected)
    }

    /// 회전 방향을 저장하고 실행 중인 출력 창에 반영한다.
    ///
    /// - Parameter selected: 새 회전 방향
    private func applyDirection(_ selected: RotationDirection) {
        direction = selected
        session.setDirection(selected)
        refreshControls()
    }

    /// 슬라이더로 정한 커서 이동 배율을 저장하고 실행 중인 세션에 반영한다.
    ///
    /// 슬라이더를 움직였다는 것은 배율을 직접 정하겠다는 뜻이므로 자동을 끈다.
    ///
    /// - Parameter gain: 새 이동 배율
    private func applyCursorGain(_ gain: Double) {
        cursorGain = gain
        isCursorGainAutomatic = false
        session.setCursorGain(CGFloat(effectiveCursorGain))
        refreshControls()
    }

    /// 커서 이동 배율의 자동 여부를 저장하고 실행 중인 세션에 반영한다.
    ///
    /// - Parameter isOn: 자동으로 정할지 여부
    private func applyCursorGainAutomatic(_ isOn: Bool) {
        isCursorGainAutomatic = isOn
        session.setCursorGain(CGFloat(effectiveCursorGain))
        refreshControls()
    }

    /// 화면 구성이 바뀌면 불린다. 메인 화면이 바뀌었을 수 있으므로 자동 배율을 다시 계산한다.
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        session.setCursorGain(CGFloat(effectiveCursorGain))
        refreshControls()
    }

    /// 메뉴 항목과 제어 창의 표시를 현재 상태에 맞춘다.
    private func refreshControls() {
        pivotItem.state = session.isRunning ? .on : .off
        pivotItem.isEnabled = !isBusy
        let current = direction
        for (option, item) in directionItems {
            item.state = option == current ? .on : .off
        }
        controlPanel.update(
            isRunning: session.isRunning,
            isBusy: isBusy,
            direction: current,
            cursorGain: effectiveCursorGain,
            isCursorGainAutomatic: isCursorGainAutomatic,
            restoreOnLaunch: restoreOnLaunch
        )
    }

    /// 세로 모드를 켜지 못한 이유를 알림 창으로 보여 준다.
    ///
    /// - Parameter error: 발생한 오류
    private func showError(_ error: Error) {
        pivotLog.error("start failed: \(error.localizedDescription, privacy: .public)")
        let alert = NSAlert()
        alert.messageText = "세로 모드를 켜지 못했습니다"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "확인")
        // 권한 문제면 해당 설정 화면을 바로 열 수 있게 한다.
        let isPermissionError: Bool
        if case PivotError.screenRecordingDenied = error {
            isPermissionError = true
            alert.addButton(withTitle: "설정 열기")
        } else {
            isPermissionError = false
        }
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if isPermissionError && response == .alertSecondButtonReturn,
            let url = URL(
                string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
            )
        {
            NSWorkspace.shared.open(url)
        }
    }
}
