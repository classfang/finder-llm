import AppKit

enum MenuBarIcon {
    static func make() -> NSImage {
        // 使用点坐标绘制模板图，交由菜单栏按屏幕倍率和背景着色。
        let image = NSImage(size: NSSize(width: 21, height: 18), flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            defer { ctx.restoreGState() }
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)

            let face = CGPath(roundedRect: CGRect(x: 0.8, y: 0.8, width: 16.4, height: 16.4),
                              cornerWidth: 4, cornerHeight: 4, transform: nil)
            ctx.setFillColor(gray: 0, alpha: 0.70)
            ctx.addPath(face)
            ctx.fillPath()

            // 侧脸的额头、鼻尖和下颌沿用访达双面笑脸的轮廓。
            ctx.saveGState()
            ctx.addPath(face)
            ctx.clip()
            let profile = CGMutablePath()
            profile.move(to: CGPoint(x: 10.2, y: 0))
            profile.addQuadCurve(to: CGPoint(x: 9.1, y: 2.3), control: CGPoint(x: 9.5, y: 0.8))
            profile.addLine(to: CGPoint(x: 7.5, y: 8.5))
            profile.addQuadCurve(to: CGPoint(x: 8.2, y: 9.3), control: CGPoint(x: 7.3, y: 9.3))
            profile.addLine(to: CGPoint(x: 9.7, y: 9.3))
            profile.addQuadCurve(to: CGPoint(x: 10.4, y: 18), control: CGPoint(x: 9.5, y: 14))
            profile.addLine(to: CGPoint(x: 18, y: 18))
            profile.addLine(to: CGPoint(x: 18, y: 0))
            profile.closeSubpath()
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.addPath(profile)
            ctx.fillPath()
            ctx.restoreGState()

            ctx.setBlendMode(.destinationOut)
            ctx.setLineCap(.round)
            ctx.setLineWidth(1.45)
            for x in [5.1, 12.7] {
                ctx.move(to: CGPoint(x: x, y: 6.1))
                ctx.addLine(to: CGPoint(x: x, y: 7.4))
            }
            ctx.move(to: CGPoint(x: 4.4, y: 11.4))
            ctx.addQuadCurve(to: CGPoint(x: 13.4, y: 11.4), control: CGPoint(x: 8.9, y: 15.5))
            ctx.strokePath()

            let star = starPath(in: CGRect(x: 12.6, y: 0, width: 8.4, height: 8.4))
            ctx.addPath(star)
            ctx.setLineWidth(2)
            ctx.setLineJoin(.round)
            ctx.drawPath(using: .fillStroke)
            ctx.setBlendMode(.normal)
            ctx.addPath(star)
            ctx.fillPath()
            ctx.endTransparencyLayer()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "访达智能"
        return image
    }

    static func starImage() -> NSImage {
        let size = NSSize(width: 14, height: 14)
        let image = NSImage(size: size, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.addPath(starPath(in: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)))
            ctx.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "文件摘要"
        return image
    }

    private static func starPath(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        path.move(to: point(0.5, 0))
        path.addQuadCurve(to: point(1, 0.5), control: point(7/12, 5/12))
        path.addQuadCurve(to: point(0.5, 1), control: point(7/12, 7/12))
        path.addQuadCurve(to: point(0, 0.5), control: point(5/12, 7/12))
        path.addQuadCurve(to: point(0.5, 0), control: point(5/12, 5/12))
        path.closeSubpath()
        return path
    }
}
