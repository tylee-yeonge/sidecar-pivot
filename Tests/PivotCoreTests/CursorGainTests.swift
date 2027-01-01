import CoreGraphics
import Testing

@testable import PivotCore

// 메인 화면은 1920x1080 포인트다. 세로 화면은 그 오른쪽에 1011x1349 포인트로 놓인다.
private let mainBounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
private let virtualBounds = CGRect(x: 1920, y: 298, width: 1011, height: 1349)

/// 직전 위치와 현재 위치로 배율 적용 결과를 계산한다.
private func boosted(from previous: CGPoint, to current: CGPoint, gain: CGFloat) -> CGPoint? {
    PivotGeometry.boostedPoint(
        previous: previous,
        current: current,
        gain: gain,
        virtual: virtualBounds,
        others: [mainBounds]
    )
}

@Test("배율이 1이면 커서를 옮기지 않는다")
func boostedPointIsNilWhenGainIsOne() {
    #expect(boosted(from: CGPoint(x: 2390, y: 900), to: CGPoint(x: 2400, y: 900), gain: 1) == nil)
}

@Test("커서가 움직이지 않았으면 옮기지 않는다")
func boostedPointIsNilWithoutMovement() {
    #expect(boosted(from: CGPoint(x: 2400, y: 900), to: CGPoint(x: 2400, y: 900), gain: 2) == nil)
}

@Test("직전 위치가 세로 화면 밖이면 옮기지 않는다")
func boostedPointIsNilWhenEnteringVirtualDisplay() {
    #expect(boosted(from: CGPoint(x: 1915, y: 600), to: CGPoint(x: 1925, y: 600), gain: 2) == nil)
}

@Test("한 번에 300포인트보다 멀리 움직였으면 순간 이동으로 보고 옮기지 않는다")
func boostedPointIsNilForJumps() {
    #expect(boosted(from: CGPoint(x: 2000, y: 400), to: CGPoint(x: 2600, y: 400), gain: 2) == nil)
}

@Test("세로 화면 안에서는 이동량의 (배율 - 1)배만큼 더 옮긴다")
func boostedPointAddsExtraTravelInsideVirtualDisplay() {
    let target = boosted(from: CGPoint(x: 2390, y: 904), to: CGPoint(x: 2400, y: 900), gain: 2.5)
    #expect(target == CGPoint(x: 2415, y: 894))
}

@Test("더 옮긴 위치가 다른 화면 안이면 그 화면으로 넘어간다")
func boostedPointCrossesIntoNeighborDisplay() {
    let target = boosted(from: CGPoint(x: 1935, y: 600), to: CGPoint(x: 1925, y: 600), gain: 2)
    #expect(target == CGPoint(x: 1915, y: 600))
}

@Test("더 옮긴 위치가 어느 화면에도 없으면 세로 화면 안쪽 끝에서 멈춘다")
func boostedPointStopsAtVirtualDisplayEdge() {
    let target = boosted(from: CGPoint(x: 2915, y: 1630), to: CGPoint(x: 2925, y: 1640), gain: 3)
    #expect(target == CGPoint(x: 2930, y: 1646))
}

@Test("자동 배율은 아이패드와 메인 화면의 포인트 밀도의 비다")
func automaticGainIsDensityRatio() {
    // 메인 화면 1mm에 2.8포인트가 들어가면 배율은 5.197 / 2.8 = 1.856이다.
    let gain = PivotGeometry.automaticCursorGain(referencePointsPerMillimeter: 2.8)
    #expect(abs(gain - 1.856) < 0.001)
}

@Test("메인 화면의 크기를 모르면 자동 배율은 1이다")
func automaticGainIsOneWithoutReferenceSize() {
    #expect(PivotGeometry.automaticCursorGain(referencePointsPerMillimeter: 0) == 1)
}

@Test("자동 배율은 1보다 작아지지 않고 4보다 커지지 않는다")
func automaticGainStaysInRange() {
    // 메인 화면이 아이패드보다 촘촘하면 1이다.
    #expect(PivotGeometry.automaticCursorGain(referencePointsPerMillimeter: 10) == 1)
    // 메인 화면이 아주 성기면 4에서 멈춘다.
    #expect(PivotGeometry.automaticCursorGain(referencePointsPerMillimeter: 0.5) == 4)
}
