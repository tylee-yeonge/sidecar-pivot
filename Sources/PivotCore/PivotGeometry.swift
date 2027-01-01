import CoreGraphics

/// Sidecar 화면을 다른 화면과 구분하는 기준.
///
/// 화면 이름은 시스템 언어에 따라 바뀐다. 제조사 번호와 모델 번호는 바뀌지 않는다.
/// 두 값은 macOS 27.2.1에서 Sidecar 화면이 보고한 값이다.
public enum SidecarIdentity {
    /// Sidecar 화면의 제조사 번호. ASCII로 "aapl"이다.
    public static let vendorNumber: UInt32 = 0x6161_706C
    /// Sidecar 화면의 모델 번호. ASCII로 "iPad"다.
    public static let modelNumber: UInt32 = 0x6950_6164

    /// 제조사 번호와 모델 번호가 Sidecar 화면의 값인지 판별한다.
    ///
    /// - Parameters:
    ///   - vendor: `CGDisplayVendorNumber`가 돌려준 값
    ///   - model: `CGDisplayModelNumber`가 돌려준 값
    /// - Returns: 두 값이 모두 Sidecar 화면의 값이면 true
    public static func matches(vendor: UInt32, model: UInt32) -> Bool {
        vendor == vendorNumber && model == modelNumber
    }
}

/// 세로 화면을 가로 Sidecar 화면에 그릴 때 화면을 돌리는 방향.
///
/// 원시값은 설정 저장에 쓰는 문자열이다.
public enum RotationDirection: String, CaseIterable {
    /// 화면을 시계 방향으로 90도 돌려 그린다. 아이패드는 반시계 방향으로 돌려 세운다.
    case clockwise
    /// 화면을 반시계 방향으로 90도 돌려 그린다. 아이패드는 시계 방향으로 돌려 세운다.
    case counterclockwise
}

/// 세로 모드에서 두 화면이 놓일 자리.
///
/// 좌표는 Core Graphics 전역 좌표다. 원점은 메인 화면의 왼쪽 위이고 y는 아래로 커진다.
public struct PivotLayout: Equatable {
    /// 세로 가상 디스플레이의 왼쪽 위 좌표
    public let virtualOrigin: CGPoint
    /// 옮겨 둔 Sidecar 화면의 왼쪽 위 좌표
    public let sidecarOrigin: CGPoint
}

/// 세로 모드에 필요한 좌표 계산 모음. 시스템 상태를 읽지 않는다.
public enum PivotGeometry {
    /// 가로 화면 크기의 가로와 세로를 맞바꾼다.
    ///
    /// - Parameter landscape: 가로 화면의 크기
    /// - Returns: 세로 화면의 크기
    public static func portraitSize(of landscape: CGSize) -> CGSize {
        CGSize(width: landscape.height, height: landscape.width)
    }

    /// 세로 화면과 Sidecar 화면의 자리를 계산한다.
    ///
    /// 세로 화면은 Sidecar 화면이 있던 자리에 둔다. 이때 메인 화면 쪽을 향한 변을 맞춘다.
    /// Sidecar 화면은 세로 화면에서 메인 화면의 반대쪽 모서리에 둔다.
    /// 모서리 한 점에서만 닿으므로 커서가 Sidecar 화면으로 넘어가기 어렵다.
    ///
    /// - Parameters:
    ///   - sidecar: Sidecar 화면의 현재 영역
    ///   - main: 메인 화면의 영역
    /// - Returns: 두 화면의 새 원점
    public static func layout(sidecar: CGRect, main: CGRect) -> PivotLayout {
        let size = portraitSize(of: sidecar.size)
        // Sidecar 화면이 메인 화면의 왼쪽이나 위에 있으면 반대쪽 변을 기준으로 맞춘다.
        let isLeftOfMain = sidecar.maxX <= main.minX
        let isAboveMain = sidecar.maxY <= main.minY
        let virtualX = isLeftOfMain ? sidecar.maxX - size.width : sidecar.minX
        let virtualY = isAboveMain ? sidecar.maxY - size.height : sidecar.minY
        // Sidecar 화면은 세로 화면의 바깥쪽 모서리에 꼭짓점만 닿게 둔다.
        let parkedX = isLeftOfMain ? virtualX - sidecar.width : virtualX + size.width
        let parkedY = isAboveMain ? virtualY - sidecar.height : virtualY + size.height
        return PivotLayout(
            virtualOrigin: CGPoint(x: virtualX, y: virtualY),
            sidecarOrigin: CGPoint(x: parkedX, y: parkedY)
        )
    }

    /// 주어진 점에서 가장 가까운, 화면 안쪽의 점을 찾는다.
    ///
    /// 커서가 Sidecar 화면으로 들어왔을 때 돌려보낼 위치를 정하는 데 쓴다.
    ///
    /// - Parameters:
    ///   - point: 현재 커서 위치
    ///   - displays: 커서가 있어도 되는 화면들의 영역
    /// - Returns: 가장 가까운 화면 안쪽의 점. 화면이 없으면 nil
    public static func nearestPoint(to point: CGPoint, in displays: [CGRect]) -> CGPoint? {
        var best: CGPoint?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for display in displays {
            // 화면의 오른쪽 끝과 아래 끝 좌표는 화면 밖이므로 1을 뺀 범위로 자른다.
            let clamped = CGPoint(
                x: min(max(point.x, display.minX), display.maxX - 1),
                y: min(max(point.y, display.minY), display.maxY - 1)
            )
            let dx = clamped.x - point.x
            let dy = clamped.y - point.y
            let distance = dx * dx + dy * dy
            if distance < bestDistance {
                bestDistance = distance
                best = clamped
            }
        }
        return best
    }

    /// Core Graphics 전역 좌표의 사각형을 AppKit 좌표의 사각형으로 바꾼다.
    ///
    /// Core Graphics는 왼쪽 위가 원점이고 y가 아래로 커진다.
    /// AppKit은 메인 화면의 왼쪽 아래가 원점이고 y가 위로 커진다.
    ///
    /// - Parameters:
    ///   - rect: Core Graphics 전역 좌표의 사각형
    ///   - primaryHeight: 메인 화면의 높이(포인트)
    /// - Returns: AppKit 좌표의 사각형
    public static func cocoaFrame(for rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// 세로 화면을 가로 화면에 그릴 때의 회전 각도를 돌려준다.
    ///
    /// Core Animation은 y축이 위를 향하므로 양수 각도가 반시계 방향이다.
    ///
    /// - Parameter direction: 화면을 돌리는 방향
    /// - Returns: 회전 각도(라디안). 시계 방향은 음수, 반시계 방향은 양수다
    public static func rotationAngle(for direction: RotationDirection) -> CGFloat {
        switch direction {
        case .clockwise:
            return -CGFloat.pi / 2
        case .counterclockwise:
            return CGFloat.pi / 2
        }
    }
}
