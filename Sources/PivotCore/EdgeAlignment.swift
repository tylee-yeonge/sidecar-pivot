import CoreGraphics

/// 메인 화면과 세로 화면의 경계에서 커서의 높이를 실제 위치에 맞게 바꾸는 계산.
///
/// macOS는 화면을 포인트 수로 이어 붙인다. 두 화면의 포인트 밀도가 다르면 커서가 경계를 넘을 때
/// 실제 높이가 어긋난다. 이 타입은 높이를 mm로 환산해 건너편 화면의 같은 높이를 돌려준다.
/// 좌표는 Core Graphics 전역 좌표다. 시스템 상태를 읽지 않는다.
public struct EdgeAlignment: Equatable {
    /// 메인 화면의 영역
    public let main: CGRect
    /// 세로 가상 디스플레이의 영역
    public let virtual: CGRect
    /// 메인 화면 1mm 안에 들어가는 포인트 수
    public let mainDensity: CGFloat
    /// 세로 화면 1mm 안에 들어가는 포인트 수
    public let virtualDensity: CGFloat
    /// 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm). 아이패드가 더 아래에 있으면 양수다.
    public let offset: CGFloat
    /// 세로 화면이 메인 화면의 오른쪽에 붙어 있는지 여부. 거짓이면 왼쪽에 붙어 있다.
    private let isVirtualOnRight: Bool

    /// 계산기를 만든다.
    ///
    /// - Parameters:
    ///   - main: 메인 화면의 영역
    ///   - virtual: 세로 가상 디스플레이의 영역
    ///   - mainDensity: 메인 화면의 포인트 밀도. 화면이 실제 크기를 보고하지 않으면 0이다
    ///   - virtualDensity: 세로 화면의 포인트 밀도
    ///   - offset: 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm)
    /// - Returns: 밀도를 모르거나 두 화면이 좌우로 붙어 있지 않으면 nil
    public init?(main: CGRect, virtual: CGRect, mainDensity: CGFloat, virtualDensity: CGFloat, offset: CGFloat) {
        guard mainDensity > 0, virtualDensity > 0 else {
            return nil
        }
        if virtual.minX == main.maxX {
            isVirtualOnRight = true
        } else if virtual.maxX == main.minX {
            isVirtualOnRight = false
        } else {
            return nil
        }
        self.main = main
        self.virtual = virtual
        self.mainDensity = mainDensity
        self.virtualDensity = virtualDensity
        self.offset = offset
    }

    /// 두 화면의 아래쪽 끝을 맞췄을 때의 `offset` 값을 계산한다.
    ///
    /// 두 화면을 같은 책상에 세우면 아래쪽 끝이 대체로 맞는다. 위치 설정의 기본값으로 쓴다.
    ///
    /// - Parameters:
    ///   - mainHeight: 메인 화면의 높이(포인트)
    ///   - mainDensity: 메인 화면의 포인트 밀도
    ///   - virtualHeight: 세로 화면의 높이(포인트)
    ///   - virtualDensity: 세로 화면의 포인트 밀도
    /// - Returns: 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm)
    public static func bottomAlignedOffset(
        mainHeight: CGFloat,
        mainDensity: CGFloat,
        virtualHeight: CGFloat,
        virtualDensity: CGFloat
    ) -> CGFloat {
        mainHeight / mainDensity - virtualHeight / virtualDensity
    }

    /// 두 화면에서 같은 실제 높이에 있는 선 두 쌍으로 아이패드의 위치와 메인 화면의 밀도를 구한다.
    ///
    /// 사용자가 메인 화면의 선을 끌어 세로 화면의 선과 일직선으로 맞춘 결과를 받는다.
    /// 두 쌍이 있으면 위치와 크기 비율이 함께 정해지므로, 메인 화면이 보고하는 실제 크기를 쓰지 않는다.
    ///
    /// - Parameters:
    ///   - main: 메인 화면의 영역
    ///   - virtual: 세로 가상 디스플레이의 영역
    ///   - virtualDensity: 세로 화면의 포인트 밀도
    ///   - mainAnchors: 메인 화면 위의 두 선의 y 좌표. 위쪽 선이 먼저다
    ///   - virtualAnchors: 세로 화면 위의 두 선의 y 좌표. 위쪽 선이 먼저다
    /// - Returns: 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm)와 메인 화면의 포인트 밀도.
    ///   어느 한쪽의 두 선이 같은 자리에 있거나 순서가 뒤집혔으면 nil
    public static func calibration(
        main: CGRect,
        virtual: CGRect,
        virtualDensity: CGFloat,
        mainAnchors: (CGFloat, CGFloat),
        virtualAnchors: (CGFloat, CGFloat)
    ) -> (offset: CGFloat, mainDensity: CGFloat)? {
        let mainSpan = mainAnchors.1 - mainAnchors.0
        let virtualSpan = virtualAnchors.1 - virtualAnchors.0
        guard virtualDensity > 0, mainSpan > 0, virtualSpan > 0 else {
            return nil
        }
        // 두 선 사이의 실제 거리는 두 화면에서 같다. 이 거리로 메인 화면의 밀도를 구한다.
        let mainDensity = mainSpan * virtualDensity / virtualSpan
        // 위쪽 선의 높이를 두 화면에서 각각 mm로 환산한 값의 차가 아이패드의 위치다.
        let offset = (mainAnchors.0 - main.minY) / mainDensity - (virtualAnchors.0 - virtual.minY) / virtualDensity
        return (offset, mainDensity)
    }

    /// 메인 화면의 y 좌표를 세로 화면의 같은 실제 높이의 y 좌표로 바꾼다.
    ///
    /// - Parameter y: 메인 화면 위의 y 좌표
    /// - Returns: 세로 화면 위의 y 좌표. 그 높이에 아이패드가 없으면 nil
    public func virtualY(forMainY y: CGFloat) -> CGFloat? {
        let result = rawVirtualY(forMainY: y)
        return result >= virtual.minY && result < virtual.maxY ? result : nil
    }

    /// 세로 화면의 y 좌표를 메인 화면의 같은 실제 높이의 y 좌표로 바꾼다.
    ///
    /// - Parameter y: 세로 화면 위의 y 좌표
    /// - Returns: 메인 화면 위의 y 좌표. 그 높이에 메인 화면이 없으면 nil
    public func mainY(forVirtualY y: CGFloat) -> CGFloat? {
        let result = rawMainY(forVirtualY: y)
        return result >= main.minY && result < main.maxY ? result : nil
    }

    /// 마우스 이동 한 번에 대해 커서를 옮길 자리를 계산한다.
    ///
    /// 두 가지 경우에 커서를 옮긴다.
    /// 첫째, macOS가 커서를 건너편 화면으로 넘겼으면 넘기 전의 높이에 맞는 자리로 옮긴다.
    /// 둘째, 커서가 건너편 화면과 닿지 않은 변에 막혀 있는데 건너편 쪽으로 밀면,
    /// 그 높이에 건너편 화면이 실제로 있을 때 건너편으로 옮긴다.
    ///
    /// - Parameters:
    ///   - previous: 직전 이동 때의 커서 위치
    ///   - current: 지금의 커서 위치
    ///   - deltaX: 이번 이동의 가로 이동량. 커서가 변에 막혀 움직이지 못해도 값이 온다
    /// - Returns: 커서를 옮길 정수 좌표. 옮길 필요가 없으면 nil
    public func target(previous: CGPoint, current: CGPoint, deltaX: CGFloat) -> CGPoint? {
        // macOS가 커서를 메인 화면에서 세로 화면으로 넘겼다. 아이패드가 없는 높이였으면 가장 가까운 끝으로 보낸다.
        if main.contains(previous) && virtual.contains(current) {
            return snapped(x: current.x, y: rawVirtualY(forMainY: previous.y), into: virtual)
        }
        // macOS가 커서를 세로 화면에서 메인 화면으로 넘겼다.
        if virtual.contains(previous) && main.contains(current) {
            return snapped(x: current.x, y: rawMainY(forVirtualY: previous.y), into: main)
        }

        // 여기부터는 커서가 변에 막혀 있는 경우다. 건너편 화면과 맞닿는 열의 x 좌표를 구한다.
        let mainEdgeX = isVirtualOnRight ? main.maxX - 1 : main.minX
        let virtualEdgeX = isVirtualOnRight ? virtual.minX : virtual.maxX - 1
        let isTowardMain = isVirtualOnRight ? deltaX < 0 : deltaX > 0
        let isTowardVirtual = isVirtualOnRight ? deltaX > 0 : deltaX < 0

        // 세로 화면의 변에서 메인 화면 쪽으로 민다.
        // 같은 y에 메인 화면이 닿아 있으면 macOS가 스스로 넘기므로 손대지 않는다.
        if virtual.contains(current), isTowardMain,
            isVirtualOnRight ? current.x < virtual.minX + 1 : current.x >= virtual.maxX - 1,
            !main.contains(CGPoint(x: mainEdgeX, y: current.y)),
            let y = mainY(forVirtualY: current.y)
        {
            return snapped(x: mainEdgeX, y: y, into: main)
        }
        // 메인 화면의 변에서 세로 화면 쪽으로 민다.
        if main.contains(current), isTowardVirtual,
            isVirtualOnRight ? current.x >= main.maxX - 1 : current.x < main.minX + 1,
            !virtual.contains(CGPoint(x: virtualEdgeX, y: current.y)),
            let y = virtualY(forMainY: current.y)
        {
            return snapped(x: virtualEdgeX, y: y, into: virtual)
        }
        return nil
    }

    /// 메인 화면의 y 좌표에 대응하는 세로 화면의 y 좌표를 범위 확인 없이 계산한다.
    private func rawVirtualY(forMainY y: CGFloat) -> CGFloat {
        // 메인 화면의 위쪽 끝에서 잰 높이(mm)에서 아이패드의 위쪽 끝까지의 거리를 뺀다.
        let fromVirtualTop = (y - main.minY) / mainDensity - offset
        return virtual.minY + fromVirtualTop * virtualDensity
    }

    /// 세로 화면의 y 좌표에 대응하는 메인 화면의 y 좌표를 범위 확인 없이 계산한다.
    private func rawMainY(forVirtualY y: CGFloat) -> CGFloat {
        let fromMainTop = offset + (y - virtual.minY) / virtualDensity
        return main.minY + fromMainTop * mainDensity
    }

    /// 좌표를 정수로 맞추고 y를 화면 안쪽으로 끌어온다.
    ///
    /// macOS는 프로그램이 옮긴 커서를 정수 좌표에 놓는다. 소수점이 남으면 실제 위치가 요청과 달라진다.
    private func snapped(x: CGFloat, y: CGFloat, into display: CGRect) -> CGPoint {
        CGPoint(
            x: x.rounded(),
            y: min(max(y.rounded(), display.minY), display.maxY - 1)
        )
    }
}
