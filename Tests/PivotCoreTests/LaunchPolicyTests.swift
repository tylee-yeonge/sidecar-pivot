import Testing

@testable import PivotCore

@Test("실행 인자로 요청하면 저장된 상태와 관계없이 세로 모드를 켠다")
func launchStartsWhenEnableIsRequested() {
    let action = LaunchPolicy.action(enableRequested: true, restoreOnLaunch: false, wasEnabled: false)
    #expect(action == .startRequested)
}

@Test("복원 설정이 켜져 있고 마지막에 켜 두었으면 세로 모드를 되살린다")
func launchRestoresWhenPivotWasEnabled() {
    let action = LaunchPolicy.action(enableRequested: false, restoreOnLaunch: true, wasEnabled: true)
    #expect(action == .startRestored)
}

@Test("마지막에 꺼 두었으면 제어 창을 띄운다")
func launchShowsControlPanelWhenPivotWasDisabled() {
    let action = LaunchPolicy.action(enableRequested: false, restoreOnLaunch: true, wasEnabled: false)
    #expect(action == .showControlPanel)
}

@Test("복원 설정이 꺼져 있으면 마지막에 켜 두었어도 제어 창을 띄운다")
func launchShowsControlPanelWhenRestoreIsOff() {
    let action = LaunchPolicy.action(enableRequested: false, restoreOnLaunch: false, wasEnabled: true)
    #expect(action == .showControlPanel)
}
