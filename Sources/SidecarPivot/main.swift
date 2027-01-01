import AppKit

// 메뉴바 앱을 시작한다.
// 최상위 코드는 메인 스레드에서 실행된다. 컴파일러에 이 사실을 알려 메인 액터 타입을 쓴다.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    // 업데이트 창과 정보 창이 앱 아이콘을 읽기 전에 번들의 아이콘 파일을 등록한다.
    AppDelegate.registerBundleIcon()
    // NSApplication은 delegate를 약한 참조로 잡는다. run()이 끝나지 않으므로 이 상수가 수명을 유지한다.
    let delegate = AppDelegate()
    app.delegate = delegate
    // 활성화 정책을 accessory로 두면 Dock 아이콘과 앱 메뉴 없이 메뉴바 항목만 보인다.
    app.setActivationPolicy(.accessory)
    app.run()
}
