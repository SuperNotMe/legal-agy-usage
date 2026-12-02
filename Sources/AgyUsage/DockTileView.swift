import AppKit
import SwiftUI

/// Dock 图标的内容视图。绘制代码与应用图标文件共用，见 DockIconRenderer。
final class DockTileView: NSView {
    var mode = DockIconMode.empty {
        didSet { needsDisplay = true }
    }

    // DockIconRenderer 的坐标原点在左上角。
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.scaleBy(x: bounds.width / DockIconRenderer.canvasSize, y: bounds.height / DockIconRenderer.canvasSize)
        DockIconRenderer.draw(mode, in: context)
    }
}

/// 用 CoreGraphics 画 Dock 图标。画布 128 × 128 pt，原点在左上角，y 向下。
/// 调用前 NSGraphicsContext.current 必须是同一个上下文且 isFlipped 为 true，文字和 logo 才不会倒置。
@MainActor
enum DockIconRenderer {
    static let canvasSize: CGFloat = 128

    // 圆角矩形主体四边内缩 12.5 pt，与系统应用图标的视觉大小一致。
    private static let body = CGRect(x: 12.5, y: 12.5, width: 103, height: 103)
    private static let bodyCornerRadius: CGFloat = 23.2
    private static let content = body.insetBy(dx: 12, dy: 0) // 内容区宽 79 pt
    private static let ink = CGColor(gray: 0.04, alpha: 1)

    static func draw(_ mode: DockIconMode, in context: CGContext) {
        let shape = squircle(body, cornerRadius: bodyCornerRadius)

        // 底部阴影
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -2.5), blur: 6, color: CGColor(gray: 0, alpha: 0.36))
        context.addPath(shape)
        context.setFillColor(CGColor(gray: 0.85, alpha: 1))
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(shape)
        context.clip()
        drawGlass(in: context)
        switch mode {
        case .live(let model): drawLive(model, in: context)
        case .empty: drawEmpty(in: context)
        case .appIcon: drawAppIcon(in: context)
        }
        drawRim(in: context)
        context.restoreGState()

        // 暗色外描边，在浅色桌面上也能看清边缘。
        context.addPath(shape)
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.22))
        context.setLineWidth(0.5)
        context.strokePath()
    }

    /// PNG 图片。`pixelSize` 是边长像素数，画布按比例缩放。
    static func pngData(_ mode: DockIconMode, pixelSize: Int) -> Data? {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixelSize, pixelsHigh: pixelSize,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        // 先把尺寸设为画布的 pt 数，再创建上下文：上下文按像素自动缩放，阴影和描边也随之缩放。
        bitmap.size = NSSize(width: canvasSize, height: canvasSize)
        guard let bitmapContext = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

        let context = bitmapContext.cgContext
        context.translateBy(x: 0, y: canvasSize)
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw(mode, in: context)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])
    }

    /// 导出 iconutil 需要的全套 PNG（16x16 到 512x512@2x）到 `directory`。
    static func writeAppIconSet(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
                guard let data = pngData(.appIcon, pixelSize: points * scale) else {
                    throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: name])
                }
                try data.write(to: directory.appending(path: name))
            }
        }
    }

    // MARK: - 底座

    /// 与额度面板同一风格的银灰玻璃：上亮下暗的底色，顶部一片椭圆高光。
    /// Dock 图标只能显示画好的图片，不能透出桌面，所以玻璃质感全部用渐变画出。
    private static func drawGlass(in context: CGContext) {
        let silver = gradient([CGColor(gray: 0.95, alpha: 1), CGColor(gray: 0.855, alpha: 1), CGColor(gray: 0.775, alpha: 1)], locations: [0, 0.55, 1])
        context.drawLinearGradient(silver, start: CGPoint(x: body.midX, y: body.minY), end: CGPoint(x: body.midX, y: body.maxY), options: [])

        // 椭圆高光：把圆形径向渐变在竖直方向压扁。
        let radius: CGFloat = 65
        context.saveGState()
        context.translateBy(x: body.midX, y: body.minY - 8)
        context.scaleBy(x: 1, y: 40 / radius)
        let shine = gradient([CGColor(gray: 1, alpha: 0.95), CGColor(gray: 1, alpha: 0)], locations: [0, 1])
        context.drawRadialGradient(shine, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
        context.restoreGState()
    }

    /// 贴边 1 pt 白色高光内描边，上亮下暗。
    private static func drawRim(in context: CGContext) {
        context.saveGState()
        context.addPath(squircle(body.insetBy(dx: 0.5, dy: 0.5), cornerRadius: bodyCornerRadius - 0.5))
        context.setLineWidth(1)
        context.replacePathWithStrokedPath()
        context.clip()
        let highlight = gradient(
            [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0.55), CGColor(gray: 1, alpha: 0.4)],
            locations: [0, 0.45, 1]
        )
        context.drawLinearGradient(highlight, start: CGPoint(x: body.midX, y: body.minY), end: CGPoint(x: body.midX, y: body.maxY), options: [])
        context.restoreGState()
    }

    // MARK: - 内容

    private static func drawLive(_ model: DockIconModel, in context: CGContext) {
        // 顶行：左侧 Gemini logo 方块，右侧窗口标签。
        let tileRect = CGRect(x: content.minX, y: body.minY + 10, width: 20, height: 20)
        drawLogoTile(in: tileRect, cornerRadius: 5.5, context: context)
        let tag = NSAttributedString(string: model.windowTag, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: NSColor(white: 0.42, alpha: 1),
            .kern: 0.3,
        ])
        tag.draw(at: CGPoint(x: content.maxX - tag.size().width, y: tileRect.midY - tag.size().height / 2))

        // 中行：主额度数字和 %。三位数（100）字号小一些，并下移以对齐两位数的视觉中心。
        // 副条越多，数字越往上，给底部的进度条让出位置。
        let isFull = model.percent >= 100
        let companionCount = min(model.companions.count, 2)
        let numberFont = NSFont.monospacedSystemFont(ofSize: isFull ? 31 : 35.5, weight: .semibold)
        let percentSignFont = NSFont.systemFont(ofSize: 15, weight: .medium)
        let number = NSAttributedString(string: "\(model.percent)", attributes: [
            .font: numberFont,
            .foregroundColor: NSColor(cgColor: ink)!,
            .kern: isFull ? -1.8 : -1.5,
        ])
        let percentSign = NSAttributedString(string: "%", attributes: [
            .font: percentSignFont,
            .foregroundColor: NSColor(white: 0.48, alpha: 1),
        ])
        let numberY = body.minY + [30.5, 27.5, 24.5][companionCount] + (isFull ? 3.5 : 0)
        let numberOrigin = CGPoint(x: content.minX - 1, y: numberY)
        number.draw(at: numberOrigin)
        // % 的顶端与数字顶端对齐。
        percentSign.draw(at: CGPoint(
            x: numberOrigin.x + number.size().width + 2,
            y: numberY + (numberFont.ascender - numberFont.capHeight) - (percentSignFont.ascender - percentSignFont.capHeight)
        ))

        // 底行：主进度条，下方最多两条细副条。
        let primaryY = body.maxY - [24, 29, 33][companionCount]
        drawBar(in: context, rect: CGRect(x: content.minX, y: primaryY, width: content.width, height: 6), percent: model.percent, fill: model.tone.fill)
        for (index, companion) in model.companions.prefix(2).enumerated() {
            let rect = CGRect(x: content.minX, y: primaryY + 11 + CGFloat(index) * 7, width: content.width, height: 3)
            drawBar(in: context, rect: rect, percent: companion.percent, fill: companion.source.fill)
        }
    }

    private static func drawEmpty(in context: CGContext) {
        drawLogoTile(in: CGRect(x: body.midX - 15, y: body.minY + 16, width: 30, height: 30), cornerRadius: 8, context: context)
        let dash = NSAttributedString(string: "—", attributes: [
            .font: NSFont.systemFont(ofSize: 20, weight: .medium),
            .foregroundColor: NSColor(white: 0, alpha: 0.3),
        ])
        dash.draw(at: CGPoint(x: body.midX - dash.size().width / 2, y: body.minY + 47))
        drawBar(in: context, rect: CGRect(x: content.minX, y: body.maxY - 22, width: content.width, height: 6), percent: 0, fill: ink)
    }

    /// 应用图标不显示数字，进度条只作装饰。
    private static func drawAppIcon(in context: CGContext) {
        drawLogoTile(in: CGRect(x: body.midX - 20, y: body.minY + 16, width: 40, height: 40), cornerRadius: 10, context: context)
        drawBar(in: context, rect: CGRect(x: content.minX, y: body.maxY - 32, width: content.width, height: 6), percent: 78, fill: ink)
        drawBar(in: context, rect: CGRect(x: content.minX, y: body.maxY - 21, width: content.width, height: 3), percent: 92, fill: DockCompanionBar.Source.gemini.fill)
    }

    /// 白色圆角方块里的 Gemini logo，与额度面板的分组标题一致。
    private static func drawLogoTile(in rect: CGRect, cornerRadius: CGFloat, context: CGContext) {
        let tile = squircle(rect, cornerRadius: cornerRadius)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -1), blur: 1.5, color: CGColor(gray: 0, alpha: 0.10))
        context.addPath(tile)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(tile)
        context.clip()
        let paper = gradient([CGColor(gray: 1, alpha: 1), CGColor(gray: 0.94, alpha: 1)], locations: [0, 1])
        context.drawLinearGradient(paper, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        context.restoreGState()

        context.addPath(tile)
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.14))
        context.setLineWidth(0.5)
        context.strokePath()

        let logoRect = rect.insetBy(dx: rect.width * 0.19, dy: rect.height * 0.19)
        GeminiLogo.color.draw(in: logoRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    /// 胶囊进度条：浅灰轨道上，从左端填充剩余百分比。
    private static func drawBar(in context: CGContext, rect: CGRect, percent: Int, fill: CGColor) {
        let radius = rect.height / 2
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(CGColor(gray: 0, alpha: 0.15))
        context.fillPath()

        let width = barFillWidth(percent: percent, totalWidth: rect.width, height: rect.height)
        guard width > 0 else { return }
        let filled = CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height)
        context.addPath(CGPath(roundedRect: filled, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(fill)
        context.fillPath()
    }

    // MARK: - 工具

    /// macOS 图标的连续圆角（超椭圆）形状。
    private static func squircle(_ rect: CGRect, cornerRadius: CGFloat) -> CGPath {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect).cgPath
    }

    private static func gradient(_ colors: [CGColor], locations: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations)!
    }
}

private extension DockTone {
    /// 主进度条颜色：健康为黑色，其余两档用琥珀色和红色提醒。
    var fill: CGColor {
        switch self {
        case .healthy: CGColor(gray: 0.04, alpha: 1)
        case .warning: rgb(0xE58506)
        case .critical: rgb(0xDC2626)
        }
    }
}

private extension DockCompanionBar.Source {
    /// 副条颜色：Gemini 深灰，Claude / GPT 浅灰。
    var fill: CGColor {
        switch self {
        case .gemini: CGColor(gray: 0, alpha: 0.5)
        case .thirdParty: CGColor(gray: 0, alpha: 0.3)
        }
    }
}

/// 例：rgb(0x4285F4) → sRGB 颜色。
private func rgb(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
        green: CGFloat(hex >> 8 & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}
