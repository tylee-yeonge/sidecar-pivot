import CoreGraphics
import Testing

@testable import PivotCore

// 테스트 좌표는 이 프로젝트를 만든 기기의 실측값이다.
// 메인 화면은 1920x1080 포인트이고 1mm에 2.74포인트다.
// 세로 화면은 1011x1349 포인트이고 1mm에 5.197포인트다.
// 아이패드의 위쪽 끝은 메인 화면의 위쪽 끝보다 131mm 아래에 있다.
private let mainBounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
private let virtualBounds = CGRect(x: 1920, y: 298, width: 1011, height: 1349)

/// 세로 화면이 메인 화면의 오른쪽에 있는 배치의 계산기를 만든다.
private func alignment(offset: CGFloat = 131) -> EdgeAlignment {
    EdgeAlignment(
        main: mainBounds,
        virtual: virtualBounds,
        mainDensity: 2.74,
        virtualDensity: 5.197,
        offset: offset
    )!
}

@Test("두 화면이 좌우로 나란하지 않거나 밀도를 모르면 계산기를 만들지 않는다")
func alignmentRequiresSideBySideDisplaysAndDensities() {
    // 세로 화면이 메인 화면의 아래에 있는 배치
    let below = CGRect(x: 0, y: 1080, width: 1011, height: 1349)
    #expect(
        EdgeAlignment(main: mainBounds, virtual: below, mainDensity: 2.74, virtualDensity: 5.197, offset: 0) == nil
    )
    // 메인 화면이 실제 크기를 보고하지 않는 경우
    #expect(
        EdgeAlignment(main: mainBounds, virtual: virtualBounds, mainDensity: 0, virtualDensity: 5.197, offset: 0)
            == nil
    )
}

@Test("아래쪽 끝을 맞춘 거리는 두 화면의 실제 높이의 차다")
func bottomAlignedOffsetIsHeightDifference() {
    let offset = EdgeAlignment.bottomAlignedOffset(
        mainHeight: 1080,
        mainDensity: 2.74,
        virtualHeight: 1349,
        virtualDensity: 5.197
    )
    // 메인 화면은 394.16mm, 세로 화면은 259.57mm다.
    #expect(abs(offset - 134.59) < 0.01)
}

@Test("메인 화면의 높이를 세로 화면의 같은 실제 높이로 바꾼다")
func virtualYMatchesPhysicalHeight() {
    let result = alignment().virtualY(forMainY: 700)
    #expect(result != nil)
    #expect(abs((result ?? 0) - 944.89) < 0.01)
}

@Test("세로 화면의 높이를 메인 화면의 같은 실제 높이로 바꾼다")
func mainYMatchesPhysicalHeight() {
    let result = alignment().mainY(forVirtualY: 945)
    #expect(result != nil)
    #expect(abs((result ?? 0) - 700.06) < 0.01)
}

@Test("건너편 화면이 실제로 없는 높이는 바꿀 수 없다")
func conversionIsNilOutsidePhysicalRange() {
    // 메인 화면의 y 320은 위에서 116.8mm다. 아이패드의 위쪽 끝(131mm)보다 높다.
    #expect(alignment().virtualY(forMainY: 320) == nil)
    // 아이패드를 200mm 아래로 내리면 세로 화면의 y 1400은 메인 화면의 아래쪽 끝보다 낮다.
    #expect(alignment(offset: 200).mainY(forVirtualY: 1400) == nil)
}

@Test("메인 화면에서 세로 화면으로 넘으면 같은 실제 높이로 옮긴다")
func crossingIntoVirtualDisplayIsRemapped() {
    let target = alignment().target(
        previous: CGPoint(x: 1919, y: 700),
        current: CGPoint(x: 1922, y: 700),
        deltaX: 3
    )
    #expect(target == CGPoint(x: 1922, y: 945))
}

@Test("세로 화면에서 메인 화면으로 넘으면 같은 실제 높이로 옮긴다")
func crossingIntoMainDisplayIsRemapped() {
    let target = alignment().target(
        previous: CGPoint(x: 1921, y: 945),
        current: CGPoint(x: 1917, y: 945),
        deltaX: -4
    )
    #expect(target == CGPoint(x: 1917, y: 700))
}

@Test("아이패드가 없는 높이에서 넘으면 세로 화면의 가장 가까운 끝으로 옮긴다")
func crossingOutsidePhysicalRangeClampsToNearestEnd() {
    // 메인 화면의 y 320은 아이패드의 위쪽 끝보다 높다.
    let target = alignment().target(
        previous: CGPoint(x: 1919, y: 320),
        current: CGPoint(x: 1921, y: 320),
        deltaX: 2
    )
    #expect(target == CGPoint(x: 1921, y: 298))
}

@Test("세로 화면의 닿지 않은 변에서 메인 화면 쪽으로 밀면 메인 화면으로 옮긴다")
func pushingAgainstDetachedEdgeCrossesToMain() {
    // 세로 화면의 y 1400은 메인 화면의 아래쪽 끝(1080)보다 낮아 macOS의 배치에서는 닿지 않는다.
    let target = alignment().target(
        previous: CGPoint(x: 1920, y: 1400),
        current: CGPoint(x: 1920, y: 1400),
        deltaX: -3
    )
    #expect(target == CGPoint(x: 1919, y: 940))
}

@Test("닿지 않은 변에서도 메인 화면이 실제로 없는 높이면 옮기지 않는다")
func pushingAgainstDetachedEdgeStaysWhenMainIsAbsent() {
    let target = alignment(offset: 200).target(
        previous: CGPoint(x: 1920, y: 1400),
        current: CGPoint(x: 1920, y: 1400),
        deltaX: -3
    )
    #expect(target == nil)
}

@Test("변에 붙어 있어도 메인 화면 쪽으로 밀지 않으면 옮기지 않는다")
func movingAlongDetachedEdgeDoesNotCross() {
    let edge = CGPoint(x: 1920, y: 1400)
    #expect(alignment().target(previous: edge, current: edge, deltaX: 0) == nil)
    #expect(alignment().target(previous: edge, current: edge, deltaX: 2) == nil)
}

@Test("macOS가 스스로 넘겨 주는 높이에서는 미는 움직임으로 옮기지 않는다")
func pushingAtAttachedEdgeIsLeftToSystem() {
    // 세로 화면의 y 700은 메인 화면과 닿아 있다. macOS가 커서를 넘긴 뒤에 높이만 바꾼다.
    let edge = CGPoint(x: 1920, y: 700)
    #expect(alignment().target(previous: edge, current: edge, deltaX: -3) == nil)
}

@Test("한 화면 안에서 움직이면 옮기지 않는다")
func movingInsideOneDisplayDoesNothing() {
    let insideMain = alignment().target(
        previous: CGPoint(x: 900, y: 500),
        current: CGPoint(x: 905, y: 503),
        deltaX: 5
    )
    #expect(insideMain == nil)
    let insideVirtual = alignment().target(
        previous: CGPoint(x: 2400, y: 900),
        current: CGPoint(x: 2390, y: 905),
        deltaX: -10
    )
    #expect(insideVirtual == nil)
}

@Test("세로 화면이 메인 화면의 왼쪽에 있어도 같은 방식으로 옮긴다")
func alignmentWorksWhenVirtualDisplayIsLeftOfMain() {
    let left = EdgeAlignment(
        main: mainBounds,
        virtual: CGRect(x: -1011, y: 0, width: 1011, height: 1349),
        mainDensity: 2.74,
        virtualDensity: 5.197,
        offset: 131
    )!
    // 메인 화면의 y 700은 위에서 255.47mm다. 아이패드의 위쪽 끝에서 124.47mm 아래이고, 세로 화면의 y 647이다.
    let crossing = left.target(
        previous: CGPoint(x: 1, y: 700),
        current: CGPoint(x: -2, y: 700),
        deltaX: -3
    )
    #expect(crossing == CGPoint(x: -2, y: 647))
    // 세로 화면의 y 1200은 메인 화면의 아래쪽 끝보다 낮다. 오른쪽 변에서 오른쪽으로 밀면 메인 화면으로 간다.
    let pushing = left.target(
        previous: CGPoint(x: -1, y: 1200),
        current: CGPoint(x: -1, y: 1200),
        deltaX: 4
    )
    #expect(pushing == CGPoint(x: 0, y: 992))
}

@Test("선 두 쌍의 높이에서 아이패드의 위치와 메인 화면의 밀도를 구한다")
func calibrationRecoversOffsetAndDensity() {
    // 세로 화면의 선은 높이의 25%와 75% 자리다. 메인 화면의 선은 위치 131mm, 밀도 2.74에서 같은 실제 높이가 되는 자리다.
    let result = EdgeAlignment.calibration(
        main: mainBounds,
        virtual: virtualBounds,
        virtualDensity: 5.197,
        mainAnchors: (536.75, 892.36),
        virtualAnchors: (635.25, 1309.75)
    )
    #expect(result != nil)
    #expect(abs((result?.offset ?? 0) - 131) < 0.05)
    #expect(abs((result?.mainDensity ?? 0) - 2.74) < 0.001)
}

@Test("맞춘 값으로 만든 계산기는 두 쌍의 선을 서로 이어 준다")
func calibratedAlignmentMapsAnchorsOntoEachOther() {
    let result = EdgeAlignment.calibration(
        main: mainBounds,
        virtual: virtualBounds,
        virtualDensity: 5.197,
        mainAnchors: (400, 900),
        virtualAnchors: (635.25, 1309.75)
    )!
    let calibrated = EdgeAlignment(
        main: mainBounds,
        virtual: virtualBounds,
        mainDensity: result.mainDensity,
        virtualDensity: 5.197,
        offset: result.offset
    )!
    #expect(abs((calibrated.virtualY(forMainY: 400) ?? 0) - 635.25) < 0.01)
    #expect(abs((calibrated.virtualY(forMainY: 900) ?? 0) - 1309.75) < 0.01)
    #expect(abs((calibrated.mainY(forVirtualY: 1309.75) ?? 0) - 900) < 0.01)
}

@Test("두 선의 순서가 뒤집혔거나 같은 자리에 있으면 값을 구하지 않는다")
func calibrationRejectsDegenerateAnchors() {
    let same = EdgeAlignment.calibration(
        main: mainBounds,
        virtual: virtualBounds,
        virtualDensity: 5.197,
        mainAnchors: (600, 600),
        virtualAnchors: (635.25, 1309.75)
    )
    #expect(same == nil)
    let reversed = EdgeAlignment.calibration(
        main: mainBounds,
        virtual: virtualBounds,
        virtualDensity: 5.197,
        mainAnchors: (900, 400),
        virtualAnchors: (635.25, 1309.75)
    )
    #expect(reversed == nil)
}
