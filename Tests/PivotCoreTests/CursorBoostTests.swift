import CoreGraphics
import Testing

@testable import PivotCore

// 메인 화면은 1920x1080 포인트다. 세로 화면은 그 오른쪽에 1011x1349 포인트로 놓인다.
private let mainBounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
private let virtualBounds = CGRect(x: 1920, y: 298, width: 1011, height: 1349)

/// 커서 위치 하나를 보정 상태에 넘기고, 옮길 위치를 돌려받는다.
private func step(_ boost: inout CursorBoost, at point: CGPoint, gain: CGFloat) -> CGPoint? {
    boost.step(current: point, gain: gain, virtual: virtualBounds, others: [mainBounds])
}

@Test("옮길 위치는 항상 정수 좌표다")
func boostSnapsTargetToWholePoints() {
    var boost = CursorBoost()
    #expect(step(&boost, at: CGPoint(x: 2400, y: 900), gain: 2) == nil)
    // 0.3, 0.7만큼 움직이면 목표는 (2400.6, 901.4)이고 반올림하면 (2401, 901)이다.
    let target = step(&boost, at: CGPoint(x: 2400.3, y: 900.7), gain: 2)
    #expect(target == CGPoint(x: 2401, y: 901))
}

@Test("커서를 옮긴 뒤 사용자가 가만히 있으면 커서도 가만히 있다")
func boostDoesNotDriftWhenCursorIsStill() {
    var boost = CursorBoost()
    _ = step(&boost, at: CGPoint(x: 2400, y: 900), gain: 2)
    // 실제 마우스는 소수점 좌표로 움직인다.
    guard var position = step(&boost, at: CGPoint(x: 2400.3, y: 900.7), gain: 2) else {
        Issue.record("첫 이동에서 보정이 적용되어야 한다")
        return
    }
    // macOS는 옮긴 커서를 정수 좌표에 놓는다. 그 위치를 다시 읽어도 보정이 또 일어나면 안 된다.
    for _ in 0..<20 {
        position = CGPoint(x: position.x.rounded(.down), y: position.y.rounded(.down))
        #expect(step(&boost, at: position, gain: 2) == nil)
    }
}

@Test("느리게 오래 움직여도 총 이동 거리는 배율만큼이다")
func boostKeepsTotalTravelAccurate() {
    var boost = CursorBoost()
    let start = CGPoint(x: 2000, y: 900)
    var position = start
    _ = step(&boost, at: position, gain: 2)
    // 한 번에 0.3포인트씩 100번 움직인다. 사용자의 이동은 30포인트다.
    for _ in 0..<100 {
        position.x += 0.3
        if let moved = step(&boost, at: position, gain: 2) {
            position = moved
        }
    }
    // 배율 2이면 60포인트를 가야 한다. 반올림 오차는 1포인트 안쪽이어야 한다.
    #expect(abs((position.x - start.x) - 60) <= 1)
    #expect(position.y == start.y)
}

@Test("세로 화면의 끝에서는 화면 밖 좌표로 보내지 않는다")
func boostNeverLeavesAllDisplays() {
    var boost = CursorBoost()
    _ = step(&boost, at: CGPoint(x: 2925.2, y: 1640.2), gain: 3)
    let target = step(&boost, at: CGPoint(x: 2930.4, y: 1646.4), gain: 3)
    #expect(target == CGPoint(x: 2930, y: 1646))
}
