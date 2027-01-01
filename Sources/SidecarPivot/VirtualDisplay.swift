import CoreGraphics
import Foundation

import CGVirtualDisplayPrivate

/// 세로 가상 디스플레이 하나를 소유한다.
///
/// 이 객체가 해제되면 시스템에서 화면이 사라진다.
final class VirtualDisplay {
    /// 시스템 설정에 보이는 화면 이름
    private static let displayName = "Sidecar Pivot"
    /// 제조사 번호. ASCII로 "SP"다. 값이 같으면 macOS가 화면별 설정을 기억한다.
    private static let vendorID: UInt32 = 0x5350
    /// 제품 번호. ASCII로 "PV"다.
    private static let productID: UInt32 = 0x5056
    /// 일련번호
    private static let serialNumber: UInt32 = 1
    /// 주사율(Hz). Sidecar 화면의 주사율과 같다.
    private static let refreshRate: Double = 60

    /// 시스템이 부여한 디스플레이 ID
    let displayID: CGDirectDisplayID
    /// 화면의 픽셀 크기. 포인트 크기의 2배다.
    let pixelSize: CGSize

    /// 비공개 가상 디스플레이 객체. 참조를 놓으면 화면이 사라진다.
    private let display: CGVirtualDisplay

    /// 세로 가상 디스플레이를 만든다.
    ///
    /// - Parameters:
    ///   - pointSize: 화면의 포인트 크기
    ///   - sizeInMillimeters: 화면의 물리 크기(mm)
    /// - Returns: 생성이나 모드 적용이 실패하면 nil
    init?(pointSize: CGSize, sizeInMillimeters: CGSize) {
        let pixelSize = CGSize(width: pointSize.width * 2, height: pointSize.height * 2)
        var created: CGVirtualDisplay?
        // 풀 밖에서 만들면 자동 해제 참조가 남아 참조를 놓아도 화면이 사라지지 않는다.
        autoreleasepool {
            let descriptor = CGVirtualDisplayDescriptor()
            descriptor.queue = DispatchQueue.main
            descriptor.name = Self.displayName
            descriptor.vendorID = Self.vendorID
            descriptor.productID = Self.productID
            descriptor.serialNum = Self.serialNumber
            descriptor.maxPixelsWide = UInt32(pixelSize.width)
            descriptor.maxPixelsHigh = UInt32(pixelSize.height)
            descriptor.sizeInMillimeters = sizeInMillimeters

            // 모드를 포인트 크기로 선언하고 hiDPI를 1로 주면 2배 픽셀 모드가 잡힌다.
            let settings = CGVirtualDisplaySettings()
            settings.hiDPI = 1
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
