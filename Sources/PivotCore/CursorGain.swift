import CoreGraphics

extension PivotGeometry {
    /// 한 번의 확인 간격에 이보다 멀리 움직였으면 순간 이동으로 본다(포인트).
    ///
    /// 손으로 움직이는 커서는 1/120초에 이만큼 가지 못한다.
    /// 다른 프로그램이 커서를 옮긴 경우를 걸러 내는 기준이다.
    public static let maxBoostableTravel: CGFloat = 300

    /// 세로 화면 위에서 커서 이동에 배율을 적용한 위치를 계산한다.
    ///
    /// macOS는 모든 화면에서 커서를 같은 포인트 수만큼 움직인다.
    /// 아이패드는 같은 길이 안에 포인트가 더 촘촘해서 커서가 느리게 보인다.
    /// 이 함수는 방금 움직인 거리의 (배율 - 1)배만큼 커서를 더 보낼 위치를 돌려준다.
    ///
    /// - Parameters:
    ///   - previous: 직전에 확인한 커서 위치
    ///   - current: 지금 확인한 커서 위치
    ///   - gain: 이동 배율. 1 이하면 적용하지 않는다
    ///   - virtual: 세로 가상 디스플레이의 영역
    ///   - others: 커서가 넘어가도 되는 다른 화면들의 영역
    /// - Returns: 커서를 옮길 위치. 옮길 필요가 없으면 nil
    public static func boostedPoint(
        previous: CGPoint,
        current: CGPoint,
        gain: CGFloat,
        virtual: CGRect,
        others: [CGRect]
    ) -> CGPoint? {
        // 두 위치가 모두 세로 화면 안일 때만 적용한다. 화면을 넘어오는 순간의 이동은 그대로 둔다.
        guard gain > 1, virtual.contains(previous), virtual.contains(current) else {
            return nil
        }
        let dx = current.x - previous.x
        let dy = current.y - previous.y
        guard dx != 0 || dy != 0 else {
            return nil
        }
        guard abs(dx) <= maxBoostableTravel, abs(dy) <= maxBoostableTravel else {
            return nil
        }
        let target = CGPoint(x: current.x + (gain - 1) * dx, y: current.y + (gain - 1) * dy)
        if virtual.contains(target) || others.contains(where: { $0.contains(target) }) {
            return target
        }
        // 어느 화면에도 없는 위치면 세로 화면의 안쪽 끝에서 멈춘다.
        return CGPoint(
            x: min(max(target.x, virtual.minX), virtual.maxX - 1),
            y: min(max(target.y, virtual.minY), virtual.maxY - 1)
        )
    }
}
