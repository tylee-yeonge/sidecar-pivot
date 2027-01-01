import AppKit

import Sparkle

/// 새 버전을 찾았을 때 묻지 않고 바로 설치할 수 있는 Sparkle 표준 화면.
///
/// 평소에는 Sparkle의 표준 화면과 똑같이 동작한다.
/// `installsWithoutAsking`이 true인 동안에는 "확인하는 중" 창과 설치 여부를 묻는 창을 건너뛴다.
/// 내려받기 진행 창과 오류 창은 그대로 보인다.
final class DirectInstallUserDriver: SPUStandardUserDriver {
    /// true면 새 버전을 찾았을 때 묻지 않고 내려받아 설치한다.
    var installsWithoutAsking = false

    /// 사용자가 시작한 확인이 시작될 때 불린다. 바로 설치할 때는 "확인하는 중" 창을 띄우지 않는다.
    ///
    /// - Parameter cancellation: 확인을 취소할 때 부를 블록
    override func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        if installsWithoutAsking {
            return
        }
        super.showUserInitiatedUpdateCheck(cancellation: cancellation)
    }

    /// 새 버전을 찾았을 때 불린다. 바로 설치할 때는 묻는 창을 띄우지 않고 설치를 고른다.
    ///
    /// - Parameters:
    ///   - appcastItem: 찾은 새 버전
    ///   - state: 내려받기 단계와 사용자가 직접 확인했는지 여부
    ///   - reply: 사용자의 선택을 Sparkle에 알리는 블록
    override func showUpdateFound(
        with appcastItem: SUAppcastItem,
        state: SPUUserUpdateState,
        reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        // 안내만 하는 항목은 내려받을 파일이 없다. 그런 항목은 표준 창으로 보인다.
        if installsWithoutAsking && !appcastItem.isInformationOnlyUpdate {
            reply(.install)
            return
        }
        super.showUpdateFound(with: appcastItem, state: state, reply: reply)
    }

    /// 내려받은 새 버전을 설치할 준비가 끝났을 때 불린다. 바로 설치할 때는 묻지 않고 설치한다.
    ///
    /// - Parameter reply: 사용자의 선택을 Sparkle에 알리는 블록
    override func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        if installsWithoutAsking {
            reply(.install)
            return
        }
        super.showReady(toInstallAndRelaunch: reply)
    }
}

/// Sparkle로 새 버전을 확인하고 설치한다.
///
/// 피드 주소와 공개 키는 `Info.plist`의 `SUFeedURL`과 `SUPublicEDKey`에서 읽는다.
/// 이 앱은 Dock 아이콘이 없어서, 다른 앱의 창 뒤에 뜬 업데이트 창은 다시 찾기 어렵다.
/// 그래서 예약된 확인에서 찾은 새 버전은 창을 맨 앞에 띄울 수 있을 때만 창으로 알리고,
/// 그렇지 않으면 메뉴 항목의 제목으로 알린다.
///
/// Sparkle은 대리자 메서드를 메인 스레드에서 부른다. 프로토콜에는 그 표시가 없어서 `@preconcurrency`로 알린다.
@MainActor
final class AppUpdater: NSObject, @preconcurrency SPUStandardUserDriverDelegate, SPUUpdaterDelegate {
    /// 새 버전 확인의 상태. 설정 창이 메시지와 버튼으로 보인다.
    enum Status: Equatable {
        /// 아직 확인하지 않았다.
        case idle
        /// 피드를 읽는 중이다.
        case checking
        /// 설치된 버전이 최신이다.
        case upToDate
        /// 새 버전이 있다. 값은 새 버전의 이름이다.
        case available(String)
        /// 피드를 읽지 못했다.
        case failed
        /// 앱이 업데이트할 수 없는 위치에서 실행 중이다.
        /// 디스크 이미지 안에서 실행했거나, 내려받은 자리에서 실행해 macOS가 읽기 전용 임시 위치로 옮겨 실행한 경우다.
        case unsupportedLocation
        /// 새 버전을 내려받아 설치하는 중이다.
        case installing
    }

    /// 평소의 메뉴 항목 제목
    private static let defaultTitle = "업데이트 확인…"

    /// 메뉴에 넣을 "업데이트 확인…" 항목. 새 버전을 제목으로 알릴 때 제목이 바뀐다.
    let menuItem = NSMenuItem(title: AppUpdater.defaultTitle, action: nil, keyEquivalent: "")
    /// 상태가 바뀌면 불린다. 설정 창의 표시를 맞추는 데 쓴다.
    var onStatusChanged: (() -> Void)?
    /// 새 버전 확인의 현재 상태
    private(set) var status: Status = .idle {
        didSet {
            if status != oldValue {
                onStatusChanged?()
            }
        }
    }

    /// 진행 중인 확인이 알려 온 결과. 확인이 끝날 때 `status`에 옮긴다.
    /// 확인이 끝나기 전에는 Sparkle이 설치 요청을 받지 않으므로, 그 전에 설치 버튼이 켜지면 안 된다.
    private var pendingResult: Status?
    /// 업데이트 화면. Sparkle의 표준 화면에 바로 설치하는 동작을 더한 것이다.
    private var driver: DirectInstallUserDriver?
    /// 피드를 읽고 새 버전을 내려받아 설치하는 Sparkle 객체. `self`를 넘겨야 해서 `init` 안에서 만든다.
    private var updater: SPUUpdater?

    /// 업데이트 확인을 시작한다. 자동 확인이 켜져 있으면 Sparkle이 정해진 주기로 피드를 읽는다.
    override init() {
        super.init()
        let driver = DirectInstallUserDriver(hostBundle: .main, delegate: self)
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: self)
        do {
            try updater.start()
            self.driver = driver
            self.updater = updater
        } catch {
            // 번들 없이 실행 파일만 실행했거나 Info.plist에 피드 주소가 없으면 시작하지 못한다.
            pivotLog.error("updater failed to start: \(error.localizedDescription, privacy: .public)")
        }
        menuItem.target = self
        menuItem.action = #selector(checkForUpdates)
    }

    /// 새 버전을 자동으로 확인할지 여부. 값은 Sparkle이 저장한다.
    var automaticallyChecksForUpdates: Bool {
        get { updater?.automaticallyChecksForUpdates ?? false }
        set { updater?.automaticallyChecksForUpdates = newValue }
    }

    /// 설정 창에 보일 확인 결과 글자. 아직 확인하지 않았으면 빈 글자다.
    var statusMessage: String {
        switch status {
        case .idle:
            return ""
        case .checking:
            return "확인하는 중…"
        case .upToDate:
            return "최신 버전입니다"
        case .available(let version):
            return "새 버전 \(version) 있음"
        case .failed:
            return "확인하지 못했습니다"
        case .unsupportedLocation:
            return "Applications 폴더에서 실행하세요"
        case .installing:
            return "업데이트하는 중…"
        }
    }

    /// 지금 설치를 시작할 수 있는지 여부. 새 버전을 찾았을 때만 true다.
    var canStartUpdate: Bool {
        if case .available = status {
            return true
        }
        return false
    }

    /// 새 버전이 있는지 확인만 한다. 설치를 제안하는 창은 띄우지 않고 결과를 `status`로 알린다.
    func checkLatestVersion() {
        // 진행 중인 확인이나 설치가 있으면 Sparkle은 새 확인을 무시한다. 그때의 상태는 이미 `status`에 있다.
        guard let updater, !updater.sessionInProgress else {
            return
        }
        status = .checking
        updater.checkForUpdateInformation()
    }

    /// 새 버전을 묻지 않고 내려받아 설치한다. 설치가 끝나면 앱이 다시 실행된다.
    func startUpdate() {
        guard let updater, let driver else {
            return
        }
        // 메뉴바 앱은 평소에 비활성 상태다. 활성화해야 진행 창이 다른 앱의 창 앞에 나온다.
        NSApp.activate(ignoringOtherApps: true)
        // 이미 찾아 둔 새 버전의 창이 떠 있으면 Sparkle은 그 창을 앞으로 가져온다. 이때는 그 창에서 설치를 고른다.
        if !updater.sessionInProgress {
            driver.installsWithoutAsking = true
            status = .installing
        }
        updater.checkForUpdates()
    }

    /// 새 버전을 지금 확인한다. 새 버전이 있으면 Sparkle의 창이 설치할지 묻는다.
    @objc func checkForUpdates() {
        // 메뉴바 앱은 평소에 비활성 상태다. 활성화해야 업데이트 창이 다른 앱의 창 앞에 나온다.
        NSApp.activate(ignoringOtherApps: true)
        updater?.checkForUpdates()
    }

    // MARK: - SPUUpdaterDelegate

    /// 피드에서 새 버전을 찾으면 불린다. 확인만 했을 때와 예약된 확인에서도 불린다. 결과는 확인이 끝날 때 반영한다.
    ///
    /// - Parameters:
    ///   - updater: 확인을 한 Sparkle 객체
    ///   - item: 찾은 새 버전
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        pendingResult = .available(item.displayVersionString)
    }

    /// 피드에 새 버전이 없으면 불린다. 결과는 확인이 끝날 때 반영한다.
    ///
    /// - Parameters:
    ///   - updater: 확인을 한 Sparkle 객체
    ///   - error: 새 버전이 없는 이유
    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        pendingResult = .upToDate
    }

    /// 확인이나 설치 한 번이 끝나면 불린다.
    ///
    /// - Parameters:
    ///   - updater: 확인을 한 Sparkle 객체
    ///   - updateCheck: 확인의 종류
    ///   - error: 실패했거나 취소됐으면 그 이유. 문제없이 끝났으면 nil이다
    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        driver?.installsWithoutAsking = false
        let result = pendingResult
        pendingResult = nil
        if status == .installing {
            // 설치가 끝났으면 앱이 다시 실행되므로 여기에 오지 않는다. 취소했거나 실패한 경우다.
            status = .idle
        } else if let result {
            status = result
        } else if status == .checking {
            // 새 버전이 있다는 알림도 없다는 알림도 없이 끝났다. 확인하지 못한 것이다.
            status = Self.isUnsupportedLocationError(error) ? .unsupportedLocation : .failed
        }
    }

    /// Sparkle이 앱의 위치 때문에 확인을 거부했는지 알아본다.
    ///
    /// - Parameter error: 확인이 끝날 때 Sparkle이 넘긴 오류
    /// - Returns: 디스크 이미지 안이나 macOS가 옮겨 놓은 임시 위치에서 실행 중이라 거부했으면 true
    private static func isUnsupportedLocationError(_ error: Error?) -> Bool {
        guard let error = error as NSError?, error.domain == SUSparkleErrorDomain else {
            return false
        }
        let codes = [SUError.runningFromDiskImageError, SUError.runningTranslocated]
        return codes.contains { Int($0.rawValue) == error.code }
    }

    // MARK: - SPUStandardUserDriverDelegate

    /// 예약된 확인의 알림을 이 객체가 조절한다고 Sparkle에 알린다.
    var supportsGentleScheduledUpdateReminders: Bool {
        true
    }

    /// 예약된 확인에서 찾은 새 버전을 Sparkle이 창으로 보일지 정한다.
    ///
    /// - Parameters:
    ///   - update: 찾은 새 버전
    ///   - immediateFocus: Sparkle이 창을 맨 앞에 띄울 수 있는지 여부. 앱을 막 실행했거나 Mac을 한동안 쓰지 않았을 때 true다
    /// - Returns: 창을 맨 앞에 띄울 수 있으면 true. false면 이 객체가 메뉴 항목으로 알린다
    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    /// 새 버전을 알리기 직전에 불린다. Sparkle이 창을 띄우지 않으면 메뉴 항목의 제목으로 알린다.
    ///
    /// - Parameters:
    ///   - handleShowingUpdate: Sparkle이 창을 띄우는지 여부
    ///   - update: 찾은 새 버전
    ///   - state: 사용자가 직접 확인했는지 여부와 내려받기 단계
    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        if !handleShowingUpdate {
            menuItem.title = "새 버전 \(update.displayVersionString) 설치…"
        }
    }

    /// 사용자가 업데이트 창을 보았거나 설치 여부를 골랐을 때 불린다. 메뉴 항목의 제목을 되돌린다.
    ///
    /// - Parameter update: 사용자가 본 새 버전
    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        menuItem.title = Self.defaultTitle
    }

    /// 업데이트 확인 한 번이 끝날 때 불린다. 메뉴 항목의 제목을 되돌린다.
    func standardUserDriverWillFinishUpdateSession() {
        menuItem.title = Self.defaultTitle
    }
}
