import AppKit

import PivotCore

/// 메뉴바 항목과 설정 창을 만들고, 설정 창의 조작을 세션에 전달한다.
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
    /// 모니터와 아이패드 사이에서 커서의 높이를 맞출지 여부를 저장하는 `UserDefaults` 키
    private static let cursorAlignmentEnabledKey = "cursorAlignmentEnabled"
    /// 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm)를 저장하는 `UserDefaults` 키
    private static let iPadVerticalOffsetKey = "iPadVerticalOffset"
    /// 위치 맞추기로 구한 메인 화면의 실제 높이(mm)를 저장하는 `UserDefaults` 키
    private static let mainHeightMillimetersKey = "mainHeightMillimeters"
    /// 사용자가 마지막으로 정한 세로 모드의 켜짐 여부를 저장하는 `UserDefaults` 키
    private static let pivotEnabledKey = "pivotEnabled"

    /// 세로 모드 전환을 시작한 주체. 실패했을 때의 안내와 상태 저장 여부가 달라진다.
    private enum SwitchOrigin {
        /// 사용자가 설정 창의 스위치로 직접 조작했다.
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
    /// 메뉴의 "설정…"을 누르거나 앱을 다시 실행하면 보이는 설정 창
    private let settingsPanel = SettingsPanel()
    /// 새 버전을 확인하고 설치하는 객체
    private let updater = AppUpdater()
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

    /// 모니터와 아이패드 사이에서 커서의 높이를 맞출지 여부. 저장된 값이 없으면 true다.
    private var isCursorAlignmentEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.cursorAlignmentEnabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.cursorAlignmentEnabledKey) }
    }

    /// 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm). 사용자가 정한 적이 없으면 nil이다.
    private var iPadVerticalOffset: Double? {
        get { UserDefaults.standard.object(forKey: Self.iPadVerticalOffsetKey) as? Double }
        set { UserDefaults.standard.set(newValue, forKey: Self.iPadVerticalOffsetKey) }
    }

    /// 위치 맞추기로 구한 메인 화면의 실제 높이(mm). 맞춘 적이 없으면 nil이다.
    private var calibratedMainHeight: Double? {
        get { UserDefaults.standard.object(forKey: Self.mainHeightMillimetersKey) as? Double }
        set { UserDefaults.standard.set(newValue, forKey: Self.mainHeightMillimetersKey) }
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

    /// 번들의 아이콘 파일을 앱 아이콘으로 등록한다. 앱이 아이콘을 처음 읽기 전에 불러야 한다.
    ///
    /// macOS는 앱 아이콘을 그릴 때마다 아이콘 서비스에 그림을 요청한다. 서비스가 그림을 아직 만들지 못했으면
    /// 기본 아이콘이 대신 그려진다. 업데이트 창과 정보 창이 이 아이콘을 쓴다.
    /// 파일에서 읽은 그림을 앱 아이콘 이름으로 등록해 두면 두 창이 그 그림을 쓴다.
    /// 한 번 읽은 뒤에는 시스템의 그림이 그 이름을 차지해서 등록할 수 없다.
    static func registerBundleIcon() {
        guard let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String,
            let url = Bundle.main.url(forResource: name, withExtension: "icns"),
            let icon = NSImage(contentsOf: url),
            icon.setName(NSImage.applicationIconName)
        else {
            return
        }
        // NSApplication이 이 그림을 강한 참조로 잡는다. 등록한 그림이 앱이 끝날 때까지 남는다.
        NSApplication.shared.applicationIconImage = icon
    }

    /// 앱이 시작되면 메뉴바 항목을 만들고, 저장된 상태에 따라 세로 모드를 켜거나 메뉴바에서 기다린다.
    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "rectangle.portrait.rotate",
            accessibilityDescription: "Sidecar Pivot"
        )

        // 메뉴는 창을 여는 항목과 종료만 담는다. 세로 모드와 회전 방향은 설정 창에서 바꾼다.
        let menu = NSMenu()
        let settingsItem = NSMenuItem(title: "설정…", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(updater.menuItem)
        let aboutItem = NSMenuItem(title: "Sidecar Pivot 정보", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)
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

        settingsPanel.onTogglePivot = { [weak self] in
            self?.togglePivot()
        }
        settingsPanel.onSelectDirection = { [weak self] selected in
            self?.applyDirection(selected)
        }
        settingsPanel.onChangeCursorGain = { [weak self] gain in
            self?.applyCursorGain(gain)
        }
        settingsPanel.onChangeCursorGainAutomatic = { [weak self] isOn in
            self?.applyCursorGainAutomatic(isOn)
        }
        settingsPanel.onChangeCursorAlignmentEnabled = { [weak self] isOn in
            self?.isCursorAlignmentEnabled = isOn
            self?.applyCursorAlignment()
        }
        settingsPanel.onCalibrate = { [weak self] in
            self?.startCalibration()
        }
        settingsPanel.onChangeRestoreOnLaunch = { [weak self] isOn in
            self?.restoreOnLaunch = isOn
        }
        settingsPanel.onChangeAutomaticUpdateChecks = { [weak self] isOn in
            self?.updater.automaticallyChecksForUpdates = isOn
            // 자동 확인을 끄면 직접 확인하는 버튼이 보여야 한다.
            self?.refreshControls()
        }
        settingsPanel.onCheckLatestVersion = { [weak self] in
            self?.updater.checkLatestVersion()
        }
        settingsPanel.onStartUpdate = { [weak self] in
            self?.updater.startUpdate()
        }
        // 확인 결과가 나오면 설정 창의 글자와 버튼을 맞춘다.
        updater.onStatusChanged = { [weak self] in
            self?.refreshControls()
        }

        // Sidecar 연결이 끊기는 등 세션이 스스로 꺼지면 표시를 맞춘다.
        session.onStopped = { [weak self] in
            self?.refreshControls()
        }
        // 저장된 커서 높이 맞춤 설정을 세션에 넘겨 둔다. 세로 모드를 켤 때 쓰인다.
        applyCursorAlignment()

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
        case .stayIdle:
            // 창을 띄우지 않고 메뉴바에서 기다린다. 설정 창은 메뉴바 아이콘의 메뉴에서 연다.
            break
        }
    }

    /// 실행 중인 앱을 다시 실행하면 불린다. 설정 창을 띄운다.
    ///
    /// 메뉴바가 좁은 화면에서는 macOS가 메뉴바 아이콘을 표시하지 않는다.
    /// 그런 화면에서도 이 경로로 설정 창에 닿을 수 있다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        pivotLog.notice("settings shown on reopen")
        settingsPanel.show()
        return false
    }

    /// 메뉴의 "설정…"을 누르면 불린다. 설정 창을 띄운다.
    @objc private func showSettings() {
        settingsPanel.show()
    }

    /// 메뉴의 "Sidecar Pivot 정보"를 누르면 불린다. 정보 창을 띄운다.
    @objc private func showAbout() {
        AboutPanel.show()
    }

    /// 세로 모드를 켜거나 끈다. 설정 창의 스위치로 직접 조작했을 때 불린다.
    private func togglePivot() {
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
                        // 앱은 메뉴바에서 기다리고, 저장된 상태는 그대로 둔다.
                        pivotLog.notice("restore skipped: sidecar not connected")
                    } else {
                        showError(error)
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

    /// 커서 높이 맞춤 설정을 세션에 반영하고 설정 창의 표시를 맞춘다.
    private func applyCursorAlignment() {
        session.setCursorAlignment(
            isEnabled: isCursorAlignmentEnabled,
            offset: iPadVerticalOffset.map { CGFloat($0) },
            mainHeight: calibratedMainHeight.map { CGFloat($0) }
        )
        refreshControls()
    }

    /// 위치 맞추기 화면을 띄운다. 사용자가 맞추고 "완료"를 누르면 결과를 저장한다.
    private func startCalibration() {
        session.beginCalibration { [weak self] result in
            guard let self else {
                return
            }
            if let result {
                self.iPadVerticalOffset = Double(result.offset)
                self.calibratedMainHeight = Double(result.mainHeight)
            }
            self.applyCursorAlignment()
        }
        // 맞추는 동안에는 버튼을 다시 누를 수 없게 표시를 맞춘다.
        refreshControls()
    }

    /// 화면 구성이 바뀌면 불린다. 메인 화면이 바뀌었을 수 있으므로 자동 배율을 다시 계산한다.
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        session.setCursorGain(CGFloat(effectiveCursorGain))
        refreshControls()
    }

    /// 설정 창의 표시를 현재 상태에 맞춘다.
    private func refreshControls() {
        settingsPanel.update(
            isRunning: session.isRunning,
            isBusy: isBusy,
            direction: direction,
            cursorGain: effectiveCursorGain,
            isCursorGainAutomatic: isCursorGainAutomatic,
            isCursorAlignmentEnabled: isCursorAlignmentEnabled,
            canCalibrate: session.canCalibrate,
            isCalibrated: iPadVerticalOffset != nil,
            restoreOnLaunch: restoreOnLaunch,
            automaticallyChecksForUpdates: updater.automaticallyChecksForUpdates,
            updateStatusMessage: updater.statusMessage,
            canStartUpdate: updater.canStartUpdate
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
