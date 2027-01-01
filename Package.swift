// swift-tools-version:5.9
import PackageDescription

// Sidecar 세로 모드 메뉴바 앱의 패키지 정의.
let package = Package(
    name: "sidecar-pivot",
    platforms: [.macOS(.v14)],
    dependencies: [
        // 자동 업데이트 프레임워크. 미리 빌드된 바이너리로 받는다.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.2"),
    ],
    targets: [
        // 비공개 클래스 CGVirtualDisplay 계열의 선언만 담는 Objective-C 타깃.
        .target(name: "CGVirtualDisplayPrivate"),
        // 화면 좌표 계산. 시스템 상태에 의존하지 않아 단위 테스트가 가능하다.
        .target(name: "PivotCore"),
        // 메뉴바 앱 실행 파일.
        .executableTarget(
            name: "SidecarPivot",
            dependencies: [
                "CGVirtualDisplayPrivate",
                "PivotCore",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            linkerSettings: [
                // 실행 파일이 앱 번들의 Contents/Frameworks에서 Sparkle 프레임워크를 찾게 한다.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .testTarget(name: "PivotCoreTests", dependencies: ["PivotCore"]),
    ]
)
