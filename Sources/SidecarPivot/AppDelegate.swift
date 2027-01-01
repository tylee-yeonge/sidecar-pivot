import AppKit

import PivotCore

/// 메뉴바 항목과 메뉴를 만들고, 메뉴 동작을 세션에 전달한다.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// 회전 방향 설정을 저장하는 `UserDefaults` 키
    private static let directionKey = "rotationDirection"

    /// 세로 모드 세션
    private let session = PivotSession()
    /// 메뉴바 항목. 참조를 놓으면 메뉴바에서 사라진다.
    private var statusItem: NSStatusItem?
    /// 메뉴바 항목과 커서 위치에서 함께 쓰는 메뉴
    private let menu = NSMenu()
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

    /// 앱이 시작되면 메뉴바 항목을 만든다.
    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "rectangle.portrait.rotate",
            accessibilityDescription: "Sidecar Pivot"
        )

        pivotItem.target = self
        pivotItem.action = #selector(togglePivot)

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

        // Sidecar 연결이 끊기는 등 세션이 스스로 꺼지면 메뉴 표시를 맞춘다.
        session.onStopped = { [weak self] in
            self?.refreshMenu()
        }
        refreshMenu()

        // 실행 인자 --enable이 있으면 곧바로 세로 모드를 켠다.
        if CommandLine.arguments.contains("--enable") {
            togglePivot()
        } else {
            // 메뉴바 아이콘이 가려진 화면에서도 앱이 떴음을 알 수 있게 메뉴를 한 번 띄운다.
            // 메뉴가 열려 있는 동안 메인 큐가 멈추지 않도록, 디스패치 큐가 아닌 실행 루프 블록으로 부른다.
            RunLoop.main.perform { [weak self] in
                MainActor.assumeIsolated {
                    self?.showMenuAtCursor()
                }
            }
        }
    }

    /// 실행 중인 앱을 다시 실행하면 불린다. 커서 위치에 메뉴를 띄운다.
    ///
    /// 메뉴바가 좁은 화면에서는 macOS가 메뉴바 아이콘을 화면 밖에 둔다.
    /// 이 경로로는 어느 화면에서든 메뉴에 닿을 수 있다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMenuAtCursor()
        return false
    }

    /// "회전 방향" 메뉴 항목을 만든다. 하위 메뉴에 방향별 항목을 둔다.
    ///
    /// - Returns: 하위 메뉴가 붙은 메뉴 항목
    private func makeDirectionItem() -> NSMenuItem {
        let submenu = NSMenu()
        for option in RotationDirection.allCases {
            let item = NSMenuItem(
                title: Self.title(for: option),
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

    /// 회전 방향을 메뉴에 보일 이름으로 바꾼다.
    ///
    /// - Parameter direction: 회전 방향
    /// - Returns: 메뉴에 보일 이름
    private static func title(for direction: RotationDirection) -> String {
        switch direction {
        case .clockwise:
            return "시계 방향 90도"
        case .counterclockwise:
            return "반시계 방향 90도"
        }
    }

    /// 커서 위치에 메뉴를 띄운다. 메뉴가 닫힐 때까지 돌아오지 않는다.
    private func showMenuAtCursor() {
        pivotLog.notice("menu shown at cursor")
        // 비활성 앱이 띄운 메뉴는 바깥을 눌러도 닫히지 않는다. 먼저 앱을 활성화한다.
        NSApp.activate(ignoringOtherApps: true)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    /// 세로 모드를 켜거나 끈다.
    @objc private func togglePivot() {
        guard !isBusy else {
            return
        }
        isBusy = true
        refreshMenu()
        Task {
            if session.isRunning {
                await session.stop()
            } else {
                do {
                    try await session.start(
                        direction: direction,
                        // 실행 인자 --no-capture는 캡처 없이 배치와 출력 창만 확인할 때 쓴다.
                        captureEnabled: !CommandLine.arguments.contains("--no-capture")
                    )
                } catch {
                    showError(error)
                }
            }
            isBusy = false
            refreshMenu()
        }
    }

    /// 메뉴에서 고른 회전 방향을 저장하고 실행 중인 출력 창에 반영한다.
    ///
    /// - Parameter sender: 선택된 메뉴 항목
    @objc private func selectDirection(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
            let selected = RotationDirection(rawValue: rawValue)
        else {
            return
        }
        direction = selected
        session.setDirection(selected)
        refreshMenu()
    }

    /// 메뉴 항목의 체크 표시와 활성 상태를 현재 상태에 맞춘다.
    private func refreshMenu() {
        pivotItem.state = session.isRunning ? .on : .off
        pivotItem.isEnabled = !isBusy
        let current = direction
        for (option, item) in directionItems {
            item.state = option == current ? .on : .off
        }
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
