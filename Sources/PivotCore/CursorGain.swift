import CoreGraphics

extension PivotGeometry {
    /// 한 번의 확인 간격에 이보다 멀리 움직였으면 순간 이동으로 본다(포인트).
    ///
    /// 손으로 움직이는 커서는 1/120초에 이만큼 가지 못한다.
    /// 다른 프로그램이 커서를 옮긴 경우를 걸러 내는 기준이다.
    public static let maxBoostableTravel: CGFloat = 300

    /// 아이패드 화면 1mm 안에 들어가는 포인트 수.
    ///
    /// 아이패드 패널은 1인치에 264픽셀이고 Sidecar는 2배 배율을 쓴다. iPad mini(326픽셀)는 예외다.
    /// Sidecar 화면이 보고하는 물리 크기는 실제 패널보다 약 17% 커서 이 값을 대신 쓴다.
    public static let iPadPointsPerMillimeter: CGFloat = 264.0 / 2.0 / 25.4

    /// 커서 이동 배율의 허용 범위
    public static let cursorGainRange: ClosedRange<CGFloat> = 1...4

    /// 메인 화면과 아이패드에서 커서가 같은 길이를 가도록 하는 이동 배율을 계산한다.
    ///
    /// macOS는 모든 화면에서 커서를 같은 포인트 수만큼 움직인다.
    /// 포인트가 촘촘한 화면일수록 커서가 실제로 가는 길이가 짧다. 배율은 두 화면의 촘촘함의 비다.
    ///
    /// - Parameter referencePointsPerMillimeter: 메인 화면 1mm 안에 들어가는 포인트 수.
    ///   화면이 물리 크기를 보고하지 않으면 0이다
    /// - Returns: 1에서 4 사이의 이동 배율. 메인 화면의 크기를 모르면 1
    public static func automaticCursorGain(referencePointsPerMillimeter: CGFloat) -> CGFloat {
        guard referencePointsPerMillimeter > 0 else {
            return cursorGainRange.lowerBound
        }
        let ratio = iPadPointsPerMillimeter / referencePointsPerMillimeter
        return min(max(ratio, cursorGainRange.lowerBound), cursorGainRange.upperBound)
    }

    /// 세로 화면 위에서 커서 이동에 배율을 적용한 위치를 계산한다.
    ///
    /// 이 함수는 방금 움직인 거리의 (배율 - 1)배만큼 커서를 더 보낼 위치를 돌려준다.
    /// 돌려주는 좌표에는 소수점이 있을 수 있다. 실제로 커서를 옮길 때는 `CursorBoost`를 쓴다.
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
        return clamp(target, into: virtual)
    }

    /// 점을 사각형의 안쪽으로 끌어온다.
    ///
    /// - Parameters:
    ///   - point: 끌어올 점
    ///   - rect: 점이 들어가야 할 사각형
    /// - Returns: 사각형 안쪽의 점. 오른쪽 끝과 아래 끝은 화면 밖이므로 1을 뺀 범위로 자른다
    static func clamp(_ point: CGPoint, into rect: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(point.x, rect.minX), rect.maxX - 1),
            y: min(max(point.y, rect.minY), rect.maxY - 1)
        )
    }
}

/// 세로 화면 위의 커서 속도 보정이 확인 사이에 기억하는 상태.
///
/// macOS는 프로그램이 옮긴 커서를 정수 좌표에 놓는다. 소수점이 있는 좌표로 옮기면
/// 실제 위치가 요청과 달라지고, 그 차이를 사용자의 이동으로 착각해 커서가 저절로 흘러간다.
/// 그래서 옮길 위치를 정수로 맞추고, 버린 소수 부분은 다음 확인으로 넘긴다.
public struct CursorBoost {
    /// 직전에 확인했거나 직접 옮겨 둔 커서 위치
    private var previous: CGPoint?
    /// 정수로 맞추면서 아직 보내지 못한 이동량
    private var carry: CGPoint = .zero

    /// 초기 상태를 만든다.
    public init() {}

    /// 새로 읽은 커서 위치를 받아, 커서를 옮겨야 하면 옮길 위치를 돌려준다.
    ///
    /// - Parameters:
    ///   - current: 지금 읽은 커서 위치
    ///   - gain: 이동 배율. 1 이하면 옮기지 않는다
    ///   - virtual: 세로 가상 디스플레이의 영역
    ///   - others: 커서가 넘어가도 되는 다른 화면들의 영역
    /// - Returns: 커서를 옮길 정수 좌표. 옮길 필요가 없으면 nil
    public mutating func step(
        current: CGPoint,
        gain: CGFloat,
        virtual: CGRect,
        others: [CGRect]
    ) -> CGPoint? {
        // 위치가 그대로면 아무것도 하지 않는다. 넘겨 둔 이동량은 다음 이동 때 쓴다.
        guard let last = previous, last != current else {
            previous = current
            return nil
        }
        guard
            let target = PivotGeometry.boostedPoint(
                previous: last,
                current: current,
                gain: gain,
                virtual: virtual,
                others: others
            )
        else {
            // 세로 화면 밖이거나 순간 이동이면 넘겨 둔 이동량을 버린다.
            previous = current
            carry = .zero
            return nil
        }
        // 넘겨 둔 이동량을 더한 뒤 정수 좌표로 맞춘다.
        let desired = CGPoint(x: target.x + carry.x, y: target.y + carry.y)
        var snapped = CGPoint(x: desired.x.rounded(), y: desired.y.rounded())
        // 반올림으로 화면 밖 좌표가 되면 세로 화면 안쪽으로 끌어온다.
        if !virtual.contains(snapped) && !others.contains(where: { $0.contains(snapped) }) {
            snapped = PivotGeometry.clamp(snapped, into: virtual)
        }
        carry = CGPoint(x: desired.x - snapped.x, y: desired.y - snapped.y)
        // 다음 확인에서 방금 보낸 거리를 다시 세지 않도록 옮긴 위치를 기억한다.
        previous = snapped
        return snapped
    }
}
