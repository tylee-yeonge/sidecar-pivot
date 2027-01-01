import CoreGraphics
import Foundation

import PivotCore

/// 디스플레이 목록을 읽고 화면 배치를 바꾸는 함수 모음.
enum DisplayControl {
    /// 현재 활성 상태인 디스플레이 ID를 모두 돌려준다.
    ///
    /// 미러링으로 묶인 화면은 대표 화면 하나만 목록에 나온다.
    ///
    /// - Returns: 활성 디스플레이 ID 목록
    static func activeDisplays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        return Array(ids.prefix(Int(count)))
    }

    /// 활성 디스플레이 가운데 Sidecar 화면을 찾는다.
    ///
    /// - Returns: Sidecar 화면의 디스플레이 ID. 연결되어 있지 않으면 nil
    static func sidecarDisplay() -> CGDirectDisplayID? {
        activeDisplays().first {
            SidecarIdentity.matches(
                vendor: CGDisplayVendorNumber($0),
                model: CGDisplayModelNumber($0)
            )
        }
    }

    /// 메인 화면 1mm 안에 들어가는 포인트 수를 돌려준다.
    ///
    /// 메인 화면이 미러링 묶음이면 묶음 안에서 가장 촘촘한 화면의 값을 쓴다.
    /// 물리 크기가 가장 작은 화면이 실제로 보는 화면일 가능성이 높고, 배율이 과하게 커지지 않는다.
    ///
    /// - Returns: 포인트 밀도. 화면이 물리 크기를 보고하지 않거나,
    ///   메인 화면이 Sidecar 화면 또는 이 앱의 가상 디스플레이면 0
    static func mainPointsPerMillimeter() -> CGFloat {
        let main = CGMainDisplayID()
        let vendor = CGDisplayVendorNumber(main)
        // 아이패드 쪽 화면이 메인이면 비교할 기준 화면이 없다.
        if vendor == VirtualDisplay.vendorID
            || SidecarIdentity.matches(vendor: vendor, model: CGDisplayModelNumber(main))
        {
            return 0
        }
        // 미러링으로 묶인 화면은 활성 목록에 없으므로 온라인 목록에서 찾는다.
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        let densities = ids.prefix(Int(count))
            .filter { $0 == main || CGDisplayMirrorsDisplay($0) == main }
            .compactMap { id -> CGFloat? in
                let width = CGDisplayScreenSize(id).width
                return width > 0 ? CGDisplayBounds(id).width / width : nil
            }
        return densities.max() ?? 0
    }

    /// 여러 화면의 원점을 한 번의 설정 트랜잭션으로 바꾼다.
    ///
    /// 변경은 이 앱이 실행되는 동안만 유지된다. 앱이 끝나면 macOS가 이전 배치로 되돌린다.
    ///
    /// - Parameter origins: 디스플레이 ID와 새 원점(Core Graphics 전역 좌표)의 목록
    /// - Returns: 시스템이 설정을 받아들이면 true
    @discardableResult
    static func setOrigins(_ origins: [(display: CGDirectDisplayID, origin: CGPoint)]) -> Bool {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else {
            return false
        }
        for (display, origin) in origins {
            CGConfigureDisplayOrigin(config, display, Int32(origin.x), Int32(origin.y))
        }
        return CGCompleteDisplayConfiguration(config, .forAppOnly) == .success
    }

    /// 조건이 참이 될 때까지 짧은 간격으로 확인하며 기다린다.
    ///
    /// 디스플레이 생성과 제거는 요청 직후에 끝나지 않는다. 이 함수로 완료를 기다린다.
    ///
    /// - Parameters:
    ///   - timeout: 최대 대기 시간(초)
    ///   - condition: 확인할 조건
    /// - Returns: 시간 안에 조건이 참이 되면 true
    @MainActor
    static func waitUntil(timeout: TimeInterval = 2, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() >= deadline {
                return false
            }
            // 50ms 간격으로 다시 확인한다.
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return true
    }
}
