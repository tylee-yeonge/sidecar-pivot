// swift-tools-version:5.9
import PackageDescription

// Sidecar 세로 모드 메뉴바 앱의 패키지 정의.
let package = Package(
    name: "sidecar-pivot",
    platforms: [.macOS(.v14)],
    targets: [
        // 비공개 클래스 CGVirtualDisplay 계열의 선언만 담는 Objective-C 타깃.
        .target(name: "CGVirtualDisplayPrivate"),
        // 화면 좌표 계산. 시스템 상태에 의존하지 않아 단위 테스트가 가능하다.
        .target(name: "PivotCore"),
        // 메뉴바 앱 실행 파일.
        .executableTarget(
            name: "SidecarPivot",
            dependencies: ["CGVirtualDisplayPrivate", "PivotCore"]
        ),
        .testTarget(name: "PivotCoreTests", dependencies: ["PivotCore"]),
    ]
)
