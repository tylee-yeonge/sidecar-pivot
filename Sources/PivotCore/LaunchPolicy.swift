/// 앱을 실행한 직후에 할 일.
public enum LaunchAction: Equatable {
    /// 실행 인자로 요청받아 세로 모드를 켠다. 켜지 못하면 이유를 알린다.
    case startRequested
    /// 저장된 이전 상태에 따라 세로 모드를 되살린다. Sidecar가 없으면 조용히 제어 창을 띄운다.
    case startRestored
    /// 세로 모드를 켜지 않고 제어 창을 띄운다.
    case showControlPanel
}

/// 앱을 실행한 직후에 할 일을 정하는 규칙.
public enum LaunchPolicy {
    /// 실행 인자와 저장된 설정으로 실행 직후의 동작을 정한다.
    ///
    /// - Parameters:
    ///   - enableRequested: 실행 인자 `--enable`이 있는지 여부
    ///   - restoreOnLaunch: "실행할 때 이전 상태로 시작" 설정이 켜져 있는지 여부
    ///   - wasEnabled: 사용자가 마지막으로 세로 모드를 켜 두었는지 여부
    /// - Returns: 실행 직후에 할 일
    public static func action(
        enableRequested: Bool,
        restoreOnLaunch: Bool,
        wasEnabled: Bool
    ) -> LaunchAction {
        // 실행 인자는 저장된 상태보다 우선한다.
        if enableRequested {
            return .startRequested
        }
        if restoreOnLaunch && wasEnabled {
            return .startRestored
        }
        return .showControlPanel
    }
}
