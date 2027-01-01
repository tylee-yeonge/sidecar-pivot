import CoreGraphics
import Testing

@testable import PivotCore

// 테스트 좌표는 이 프로젝트를 만든 기기의 실측값이다.
// 메인 화면은 1920x1080 포인트, Sidecar 화면은 1349x1011 포인트다.
private let mainBounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
private let sidecarSize = CGSize(width: 1349, height: 1011)

/// Sidecar 화면이 주어진 원점에 있을 때의 배치를 계산한다.
private func layout(sidecarOrigin: CGPoint) -> PivotLayout {
    PivotGeometry.layout(sidecar: CGRect(origin: sidecarOrigin, size: sidecarSize), main: mainBounds)
}

@Test("Sidecar 판별은 제조사와 모델 번호가 모두 맞을 때만 참이다")
func sidecarIdentityMatchesOnlyAppleIPad() {
    #expect(SidecarIdentity.matches(vendor: 0x6161_706C, model: 0x6950_6164))
    #expect(!SidecarIdentity.matches(vendor: 0x843, model: 0x104))
    #expect(!SidecarIdentity.matches(vendor: 0x6161_706C, model: 0x104))
}

@Test("세로 크기는 가로와 세로를 맞바꾼 값이다")
func portraitSizeSwapsWidthAndHeight() {
    #expect(PivotGeometry.portraitSize(of: sidecarSize) == CGSize(width: 1011, height: 1349))
}

@Test("Sidecar가 메인의 오른쪽에 있으면 세로 화면이 그 자리에 오고 완충 화면과 Sidecar가 오른쪽 아래로 이어진다")
func layoutWhenSidecarIsRightOfMain() {
    let result = layout(sidecarOrigin: CGPoint(x: 1920, y: 298))
    #expect(result.virtualOrigin == CGPoint(x: 1920, y: 298))
    #expect(result.bufferOrigin == CGPoint(x: 2931, y: 1647))
    #expect(result.sidecarOrigin == CGPoint(x: 3731, y: 2247))
}

@Test("Sidecar가 메인의 왼쪽에 있으면 세로 화면의 오른쪽 변이 메인에 붙는다")
func layoutWhenSidecarIsLeftOfMain() {
    let result = layout(sidecarOrigin: CGPoint(x: -1349, y: 0))
    #expect(result.virtualOrigin == CGPoint(x: -1011, y: 0))
    #expect(result.bufferOrigin == CGPoint(x: -1811, y: 1349))
    #expect(result.sidecarOrigin == CGPoint(x: -3160, y: 1949))
}

@Test("Sidecar가 메인의 위에 있으면 세로 화면의 아래 변이 메인에 붙는다")
func layoutWhenSidecarIsAboveMain() {
    let result = layout(sidecarOrigin: CGPoint(x: 0, y: -1011))
    #expect(result.virtualOrigin == CGPoint(x: 0, y: -1349))
    #expect(result.bufferOrigin == CGPoint(x: 1011, y: -1949))
    #expect(result.sidecarOrigin == CGPoint(x: 1811, y: -2960))
}

@Test("Sidecar가 메인의 아래에 있으면 세로 화면의 위 변이 메인에 붙는다")
func layoutWhenSidecarIsBelowMain() {
    let result = layout(sidecarOrigin: CGPoint(x: 0, y: 1080))
    #expect(result.virtualOrigin == CGPoint(x: 0, y: 1080))
    #expect(result.bufferOrigin == CGPoint(x: 1011, y: 2429))
    #expect(result.sidecarOrigin == CGPoint(x: 1811, y: 3029))
}

@Test("완충 화면은 세로 화면과, Sidecar 화면은 완충 화면과 모서리 한 점에서만 만난다")
func parkedDisplaysTouchOnlyAtCorners() {
    let result = layout(sidecarOrigin: CGPoint(x: 1920, y: 298))
    let virtual = CGRect(origin: result.virtualOrigin, size: PivotGeometry.portraitSize(of: sidecarSize))
    let buffer = CGRect(origin: result.bufferOrigin, size: PivotGeometry.bufferSize)
    let parked = CGRect(origin: result.sidecarOrigin, size: sidecarSize)
    // 이웃한 두 사각형의 교집합은 가로와 세로가 모두 0인 점이어야 한다.
    #expect(virtual.intersection(buffer).size == .zero)
    #expect(!virtual.intersection(buffer).isNull)
    #expect(buffer.intersection(parked).size == .zero)
    #expect(!buffer.intersection(parked).isNull)
    // Sidecar 화면은 세로 화면과 닿지 않고, 두 화면 모두 메인 화면과 떨어져 있어야 한다.
    #expect(virtual.intersection(parked).isNull)
    #expect(!buffer.intersects(mainBounds))
    #expect(!parked.intersects(mainBounds))
}

@Test("세로 화면의 현재 자리에서 완충 화면과 Sidecar 화면의 자리를 다시 계산한다")
func parkedLayoutFollowsCurrentVirtualDisplay() {
    // 처음 배치와 같은 자리에 있으면 같은 결과가 나온다.
    let original = layout(sidecarOrigin: CGPoint(x: 1920, y: 298))
    let portrait = PivotGeometry.portraitSize(of: sidecarSize)
    let same = PivotGeometry.parkedLayout(
        virtual: CGRect(origin: original.virtualOrigin, size: portrait),
        sidecarSize: sidecarSize,
        main: mainBounds
    )
    #expect(same == original)
    // 세로 화면을 메인 화면의 왼쪽으로 옮기면 나머지 두 화면은 왼쪽 아래로 이어진다.
    let moved = PivotGeometry.parkedLayout(
        virtual: CGRect(origin: CGPoint(x: -1011, y: 0), size: portrait),
        sidecarSize: sidecarSize,
        main: mainBounds
    )
    #expect(moved.virtualOrigin == CGPoint(x: -1011, y: 0))
    #expect(moved.bufferOrigin == CGPoint(x: -1811, y: 1349))
    #expect(moved.sidecarOrigin == CGPoint(x: -3160, y: 1949))
}

@Test("커서는 가장 가까운 다른 화면의 안쪽 점으로 옮겨진다")
func nearestPointClampsIntoClosestDisplay() {
    let virtual = CGRect(x: 1920, y: 298, width: 1011, height: 1349)
    let target = PivotGeometry.nearestPoint(to: CGPoint(x: 2931, y: 1647), in: [mainBounds, virtual])
    #expect(target == CGPoint(x: 2930, y: 1646))
}

@Test("다른 화면이 없으면 옮길 곳이 없다")
func nearestPointIsNilWithoutDisplays() {
    #expect(PivotGeometry.nearestPoint(to: .zero, in: []) == nil)
}

@Test("Core Graphics 좌표를 AppKit 좌표로 바꾸면 y축이 뒤집힌다")
func cocoaFrameFlipsVerticalAxis() {
    let frame = PivotGeometry.cocoaFrame(
        for: CGRect(x: 2931, y: 1647, width: 1349, height: 1011),
        primaryHeight: 1080
    )
    #expect(frame == CGRect(x: 2931, y: -1578, width: 1349, height: 1011))
}

@Test("시계 방향은 음수 각도, 반시계 방향은 양수 각도다")
func rotationAngleFollowsDirection() {
    #expect(PivotGeometry.rotationAngle(for: .clockwise) == -CGFloat.pi / 2)
    #expect(PivotGeometry.rotationAngle(for: .counterclockwise) == CGFloat.pi / 2)
}

@Test("저장된 문자열에서 회전 방향을 되살린다. 모르는 값이면 nil이다")
func rotationDirectionRoundTripsThroughRawValue() {
    #expect(RotationDirection(rawValue: "clockwise") == .clockwise)
    #expect(RotationDirection(rawValue: "counterclockwise") == .counterclockwise)
    #expect(RotationDirection(rawValue: "sideways") == nil)
}
