import AppKit

/// 메뉴의 "Sidecar Pivot 정보"가 띄우는 정보 창.
///
/// macOS의 표준 정보 창을 쓴다. 아이콘과 앱 이름은 번들에서 오고,
/// 버전과 빌드 번호, 개발자 연락처는 이 타입이 채운다.
enum AboutPanel {
    /// 개발자의 GitHub 계정 이름
    static let developerName = "tylee-yeonge"
    /// 개발자 이메일 주소
    static let developerEmail = "tylee.yeonge@gmail.com"
    /// 소스 저장소 주소
    static let repositoryAddress = "https://github.com/tylee-yeonge/sidecar-pivot"

    /// 정보 창을 띄운다.
    @MainActor
    static func show() {
        let info = Bundle.main.infoDictionary ?? [:]
        // 번들 없이 실행 파일만 실행하면 값이 없다. 이때는 물음표로 보인다.
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        // 메뉴바 앱은 평소에 비활성 상태다. 활성화해야 창이 다른 앱의 창 앞에 나온다.
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationVersion: version,
            // 표준 정보 창은 이 값을 버전 옆의 괄호 안에 보인다.
            .version: "빌드 \(build)",
            .credits: credits(),
        ])
    }

    /// 개발자, 이메일, 저장소를 한 줄씩 적은 글을 만든다. 이메일과 저장소는 누르면 열린다.
    /// 저작권과 라이선스는 표준 정보 창이 `Info.plist`의 저작권 문구로 따로 보인다.
    ///
    /// - Returns: 정보 창의 본문에 들어갈 글
    private static func credits() -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = 4
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        // 각 줄은 이름표, 값, 눌렀을 때 열 주소다. 주소가 없으면 그냥 글자로 보인다.
        // 저장소 주소는 이름표와 "https://" 없이 보인다. 붙이면 창의 폭을 넘어 두 줄로 나뉜다.
        let rows: [(String?, String, String?)] = [
            ("개발자", developerName, nil),
            ("이메일", developerEmail, "mailto:\(developerEmail)"),
            (nil, repositoryAddress.replacingOccurrences(of: "https://", with: ""), repositoryAddress),
        ]
        let text = NSMutableAttributedString()
        for (index, row) in rows.enumerated() {
            if let label = row.0 {
                text.append(NSAttributedString(string: "\(label)  ", attributes: base))
            }
            var valueAttributes = base
            if let address = row.2, let url = URL(string: address) {
                valueAttributes[.link] = url
            }
            text.append(NSAttributedString(string: row.1, attributes: valueAttributes))
            if index < rows.count - 1 {
                text.append(NSAttributedString(string: "\n", attributes: base))
            }
        }
        return text
    }
}
