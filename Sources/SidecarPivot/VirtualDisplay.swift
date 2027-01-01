import CoreGraphics
import Foundation

import CGVirtualDisplayPrivate

/// 가상 디스플레이 하나를 소유한다.
///
/// 이 객체가 해제되면 시스템에서 화면이 사라진다.
final class VirtualDisplay {
    /// 화면의 용도. 용도에 따라 이름, 제품 번호, 픽셀 배율이 다르다.
    enum Role {
        /// 세로 화면. 캡처해서 아이패드에 그린다. 픽셀 수는 포인트의 2배다.
        case portrait
        /// 세로 화면과 Sidecar 화면 사이에 끼우는 완충 화면. 어디에도 출력하지 않으므로 픽셀 수는 포인트와 같다.
        case buffer

        /// 시스템 설정에 보이는 화면 이름
        var displayName: String {
            switch self {
            case .portrait:
                return "Sidecar Pivot"
            case .buffer:
                return "Sidecar Pivot Buffer"
            }
        }

        /// 제품 번호. 세로 화면은 ASCII로 "PV", 완충 화면은 "BF"다.
        var productID: UInt32 {
            switch self {
            case .portrait:
                return 0x5056
            case .buffer:
                return 0x4246
            }
        }

        /// 포인트 하나에 들어가는 픽셀 수(한 변 기준)
        var scale: CGFloat {
            switch self {
            case .portrait:
                return 2
            case .buffer:
                return 1
            }
        }
    }

    /// 제조사 번호. ASCII로 "SP"다. 값이 같으면 macOS가 화면별 설정을 기억한다.
    static let vendorID: UInt32 = 0x5350
    /// 일련번호
    private static let serialNumber: UInt32 = 1
    /// 주사율(Hz). Sidecar 화면의 주사율과 같다.
    private static let refreshRate: Double = 60

    /// 시스템이 부여한 디스플레이 ID
    let displayID: CGDirectDisplayID
    /// 화면의 픽셀 크기. 세로 화면은 포인트 크기의 2배다.
    let pixelSize: CGSize

    /// 비공개 가상 디스플레이 객체. 참조를 놓으면 화면이 사라진다.
    private let display: CGVirtualDisplay

    /// 가상 디스플레이를 만든다.
    ///
    /// - Parameters:
    ///   - role: 화면의 용도
    ///   - pointSize: 화면의 포인트 크기
    ///   - sizeInMillimeters: 화면의 물리 크기(mm)
    /// - Returns: 생성이나 모드 적용이 실패하면 nil
    init?(role: Role, pointSize: CGSize, sizeInMillimeters: CGSize) {
        let pixelSize = CGSize(width: pointSize.width * role.scale, height: pointSize.height * role.scale)
        var created: CGVirtualDisplay?
        // 풀 밖에서 만들면 자동 해제 참조가 남아 참조를 놓아도 화면이 사라지지 않는다.
        autoreleasepool {
            let descriptor = CGVirtualDisplayDescriptor()
            descriptor.queue = DispatchQueue.main
            descriptor.name = role.displayName
            descriptor.vendorID = Self.vendorID
            descriptor.productID = role.productID
            descriptor.serialNum = Self.serialNumber
            descriptor.maxPixelsWide = UInt32(pixelSize.width)
            descriptor.maxPixelsHigh = UInt32(pixelSize.height)
            descriptor.sizeInMillimeters = sizeInMillimeters

            // 모드를 포인트 크기로 선언하고 hiDPI를 1로 주면 2배 픽셀 모드가 잡힌다. 0이면 1배 모드다.
            let settings = CGVirtualDisplaySettings()
            settings.hiDPI = role.scale > 1 ? 1 : 0
            settings.modes = [
                CGVirtualDisplayMode(
                    width: UInt32(pointSize.width),
                    height: UInt32(pointSize.height),
                    refreshRate: Self.refreshRate
                )
            ]

            if let candidate = CGVirtualDisplay(descriptor: descriptor), candidate.apply(settings) {
                created = candidate
            }
        }
        guard let created else {
            return nil
        }
        self.display = created
        self.displayID = created.displayID
        self.pixelSize = pixelSize
    }
}
