// 앱 아이콘의 원본 그림(1024x1024 PNG)을 그려 Resources/AppIcon.png로 저장한다.
// 그림의 뜻: 가로로 누워 있던 아이패드(점선)를 세로로 돌려 세운다(실선과 화살표).
// 사용법: swift scripts/make-icon.swift
import AppKit

/// 그림판의 한 변 길이(픽셀)
let canvasSize = 1024

/// 16진수 색상값으로 색을 만든다.
func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// 끝에 화살촉이 달린 호를 그린다. 각도는 오른쪽이 0도이고 반시계 방향으로 커진다.
func drawArcArrow(
    center: CGPoint, radius: CGFloat, start: CGFloat, end: CGFloat,
    width: CGFloat, color: NSColor, head: CGFloat
) {
    let arc = NSBezierPath()
    arc.appendArc(withCenter: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
    arc.lineWidth = width
    arc.lineCapStyle = .round
    color.setStroke()
    arc.stroke()

    // 호의 끝점에서 진행 방향으로 화살촉을 붙인다.
    let theta = end * .pi / 180
    let point = CGPoint(x: center.x + radius * cos(theta), y: center.y + radius * sin(theta))
    let tangent = CGPoint(x: -sin(theta), y: cos(theta))
    let normal = CGPoint(x: cos(theta), y: sin(theta))
    let tip = CGPoint(x: point.x + tangent.x * head, y: point.y + tangent.y * head)
    let left = CGPoint(x: point.x + normal.x * head * 0.74, y: point.y + normal.y * head * 0.74)
    let right = CGPoint(x: point.x - normal.x * head * 0.74, y: point.y - normal.y * head * 0.74)
    let triangle = NSBezierPath()
    triangle.move(to: tip)
    triangle.line(to: left)
    triangle.line(to: right)
    triangle.close()
    triangle.lineJoinStyle = .round
    triangle.lineWidth = width * 0.4
    color.setFill()
    triangle.fill()
    triangle.stroke()
}

/// 아이콘 전체를 그린다. 좌표의 원점은 왼쪽 아래다.
func drawIcon() {
    // macOS 앱 아이콘의 바탕. 사방 100을 비운 둥근 사각형에 옅은 그림자를 둔다.
    let base = NSBezierPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
    shadow.shadowBlurRadius = 28
    shadow.shadowOffset = NSSize(width: 0, height: -14)
    shadow.set()
    color(0x14161F).setFill()
    base.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(0x343A52), ending: color(0x14161F))?.draw(in: base, angle: -90)

    // 태블릿이 돌아가는 축. 세로 태블릿과 가로 태블릿이 이 왼쪽 아래 꼭짓점을 함께 쓴다.
    let pivot = CGPoint(x: 236, y: 224)

    // 돌리기 전의 가로 태블릿. 세로 태블릿 밖으로 나온 오른쪽 부분만 점선으로 남긴다.
    let ghost = NSBezierPath()
    ghost.move(to: CGPoint(x: pivot.x + 340, y: pivot.y))
    ghost.line(to: CGPoint(x: pivot.x + 388, y: pivot.y))
    ghost.appendArc(withCenter: CGPoint(x: pivot.x + 388, y: pivot.y + 52), radius: 52, startAngle: 270, endAngle: 0, clockwise: false)
    ghost.line(to: CGPoint(x: pivot.x + 440, y: pivot.y + 248))
    ghost.appendArc(withCenter: CGPoint(x: pivot.x + 388, y: pivot.y + 248), radius: 52, startAngle: 0, endAngle: 90, clockwise: false)
    ghost.line(to: CGPoint(x: pivot.x + 340, y: pivot.y + 300))
    ghost.lineWidth = 18
    ghost.lineCapStyle = .round
    ghost.setLineDash([34, 30], count: 2, phase: 0)
    NSColor.white.withAlphaComponent(0.45).setStroke()
    ghost.stroke()

    // 돌려 세운 세로 태블릿. 굵은 선 하나로만 그린다.
    let tablet = NSBezierPath(
        roundedRect: CGRect(x: pivot.x, y: pivot.y, width: 300, height: 440),
        xRadius: 52, yRadius: 52
    )
    tablet.lineWidth = 38
    NSColor.white.setStroke()
    tablet.stroke()

    // 가로에서 세로로 도는 방향을 나타내는 화살표. 축을 중심으로 한 호다.
    drawArcArrow(center: pivot, radius: 590, start: 20, end: 68, width: 34, color: color(0xFFD43B), head: 74)
}

// 화면 없이 메모리의 그림판에 그린다.
guard
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: canvasSize, pixelsHigh: canvasSize,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )
else {
    fatalError("그림판을 만들지 못했다")
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
drawIcon()
NSGraphicsContext.restoreGraphicsState()

// 저장소 루트의 Resources 폴더에 쓴다. 이 스크립트는 scripts 폴더에 있다.
let scriptURL = URL(fileURLWithPath: #filePath)
let outputURL = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Resources/AppIcon.png")
guard let data = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("PNG로 바꾸지 못했다")
}
try data.write(to: outputURL)
print(outputURL.path)
