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

    // 圆角矩形主体四边内缩 12.5 pt，与系统应用图标的视觉大小一致。投影也画在这 12.5 pt 里。
    private static let body = CGRect(x: 12.5, y: 12.5, width: 103, height: 103)
    private static let bodyCornerRadius: CGFloat = 28
    private static let content = body.insetBy(dx: 12, dy: 0) // 内容区宽 79 pt
    private static let ink = CGColor(gray: 0.04, alpha: 1)

    static func draw(_ mode: DockIconMode, in context: CGContext) {
        let shape = squircle(body, cornerRadius: bodyCornerRadius)

        // 两层投影：贴边的接触阴影和柔和的环境阴影。
        for shadow in [DropShadow(offsetY: 1, blur: 2, alpha: 0.3), DropShadow(offsetY: 3.5, blur: 8, alpha: 0.22)] {
            context.saveGState()
            shadow.apply(to: context)
            context.addPath(shape)
            context.setFillColor(CGColor(gray: 0.85, alpha: 1))
            context.fillPath()
            context.restoreGState()
        }

        context.saveGState()
        context.addPath(shape)
        context.clip()
        drawGlass(in: context)
        switch mode {
        case .live(let model): drawLive(model, in: context)
        case .empty: drawEmpty(in: context)
        case .appIcon: drawAppIcon(in: context)
        }
        drawBevel(shape, in: context)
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

    /// 立体边缘：顶部亮的斜面高光，底部暗的内边，再加 1 pt 上亮下暗的白色内描边。
    private static func drawBevel(_ shape: CGPath, in context: CGContext) {
        drawInnerShadow(shape, offsetY: 1.5, blur: 2, color: CGColor(gray: 1, alpha: 1), in: context)
        drawInnerShadow(shape, offsetY: -2, blur: 5, color: CGColor(gray: 0, alpha: 0.2), in: context)

        context.saveGState()
        context.addPath(squircle(body.insetBy(dx: 0.5, dy: 0.5), cornerRadius: bodyCornerRadius - 0.5))
        context.setLineWidth(1)
        context.replacePathWithStrokedPath()
        context.clip()
        let highlight = gradient(
            [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0.5), CGColor(gray: 1, alpha: 0.15)],
            locations: [0, 0.45, 1]
        )
        context.drawLinearGradient(highlight, start: CGPoint(x: body.midX, y: body.minY), end: CGPoint(x: body.midX, y: body.maxY), options: [])
        context.restoreGState()
    }

    // MARK: - 内容

    private static func drawLive(_ model: DockIconModel, in context: CGContext) {
        // 顶行：左侧 Gemini logo 方块，右侧窗口标签。
        let tileRect = CGRect(x: content.minX, y: body.minY + 10, width: 20, height: 20)
        drawLogoTile(in: tileRect, cornerRadius: 6.6, context: context)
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
        let numberY = body.minY + [29, 26, 23.5][companionCount] + (isFull ? 3.5 : 0)
        let numberOrigin = CGPoint(x: content.minX - 1, y: numberY)
        number.draw(at: numberOrigin)
        // % 的顶端与数字顶端对齐。
        percentSign.draw(at: CGPoint(
            x: numberOrigin.x + number.size().width + 2,
            y: numberY + (numberFont.ascender - numberFont.capHeight) - (percentSignFont.ascender - percentSignFont.capHeight)
        ))

        // 底行：主进度条，下方最多两条细副条。副条越多，主条越矮，整组底边留出相同的边距。
        let layout = BarLayout.forCompanionCount(companionCount)
        var y = body.maxY - layout.bottomMargin - layout.totalHeight
        drawSegmentedBar(in: context, rect: CGRect(x: content.minX, y: y, width: content.width, height: layout.primaryHeight), percent: model.percent, fill: model.tone.fill)
        y += layout.primaryHeight
        for companion in model.companions.prefix(2) {
            y += layout.gap
            drawSegmentedBar(in: context, rect: CGRect(x: content.minX, y: y, width: content.width, height: layout.companionHeight), percent: companion.percent, fill: companion.source.fill)
            y += layout.companionHeight
        }
    }

    private static func drawEmpty(in context: CGContext) {
        drawLogoTile(in: CGRect(x: body.midX - 15, y: body.minY + 16, width: 30, height: 30), cornerRadius: 9.6, context: context)
        let dash = NSAttributedString(string: "—", attributes: [
            .font: NSFont.systemFont(ofSize: 20, weight: .medium),
            .foregroundColor: NSColor(white: 0, alpha: 0.3),
        ])
        dash.draw(at: CGPoint(x: body.midX - dash.size().width / 2, y: body.minY + 48))
        let layout = BarLayout.forCompanionCount(0)
        let bar = CGRect(x: content.minX, y: body.maxY - layout.bottomMargin - layout.primaryHeight, width: content.width, height: layout.primaryHeight)
        drawSegmentedBar(in: context, rect: bar, percent: 0, fill: ink)
    }

    /// 应用图标不显示数字，进度条只作装饰。
    private static func drawAppIcon(in context: CGContext) {
        drawLogoTile(in: CGRect(x: body.midX - 20, y: body.minY + 15, width: 40, height: 40), cornerRadius: 12, context: context)
        let layout = BarLayout.forCompanionCount(1)
        let primary = CGRect(x: content.minX, y: body.maxY - layout.bottomMargin - layout.totalHeight, width: content.width, height: layout.primaryHeight)
        drawSegmentedBar(in: context, rect: primary, percent: 78, fill: ink)
        let companion = CGRect(x: content.minX, y: primary.maxY + layout.gap, width: content.width, height: layout.companionHeight)
        drawSegmentedBar(in: context, rect: companion, percent: 92, fill: DockCompanionBar.Source.gemini.fill)
    }

    /// 白色圆角方块里的 Gemini logo，与额度面板的分组标题一致。方块带投影和斜面高光，像浮在玻璃上。
    private static func drawLogoTile(in rect: CGRect, cornerRadius: CGFloat, context: CGContext) {
        let tile = squircle(rect, cornerRadius: cornerRadius)
        for shadow in [DropShadow(offsetY: 0.6, blur: 1, alpha: 0.2), DropShadow(offsetY: 2, blur: 4, alpha: 0.14)] {
            context.saveGState()
            shadow.apply(to: context)
            context.addPath(tile)
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fillPath()
            context.restoreGState()
        }

        context.saveGState()
        context.addPath(tile)
        context.clip()
        let paper = gradient([CGColor(gray: 1, alpha: 1), CGColor(gray: 0.92, alpha: 1)], locations: [0, 1])
        context.drawLinearGradient(paper, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        context.restoreGState()
        drawInnerShadow(tile, offsetY: -1, blur: 1.5, color: CGColor(gray: 0, alpha: 0.12), in: context)

        context.addPath(tile)
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.14))
        context.setLineWidth(0.5)
        context.strokePath()

        let logoRect = rect.insetBy(dx: rect.width * 0.19, dy: rect.height * 0.19)
        GeminiLogo.color.draw(in: logoRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    /// 14 根圆角竖条组成的进度条，从左往右按剩余百分比点亮。
    /// 未点亮的竖条是玻璃上压出的凹槽，点亮的竖条带顶部高光，像凸起的按键。
    private static func drawSegmentedBar(in context: CGContext, rect: CGRect, percent: Int, fill: CGColor) {
        let count = 14
        let gap: CGFloat = 2.35
        let segmentWidth = (rect.width - gap * CGFloat(count - 1)) / CGFloat(count)
        let radius = min(segmentWidth, rect.height) / 2
        let lit = litSegmentCount(percent: percent, of: count)

        for index in 0..<count {
            let segment = CGRect(x: rect.minX + CGFloat(index) * (segmentWidth + gap), y: rect.minY, width: segmentWidth, height: rect.height)
            let path = CGPath(roundedRect: segment, cornerWidth: radius, cornerHeight: radius, transform: nil)
            if index < lit {
                drawRaisedSegment(path, in: segment, fill: fill, context: context)
            } else {
                drawGroove(path, context: context)
            }
        }
    }

    /// 凹槽：下边缘外侧一道亮边，槽内略暗，上边缘内侧有阴影。
    private static func drawGroove(_ path: CGPath, context: CGContext) {
        // 亮边只画在槽外面：先把槽本身从裁剪区挖掉，再画下移的同形状。
        context.saveGState()
        context.addRect(path.boundingBoxOfPath.insetBy(dx: -2, dy: -2))
        context.addPath(path)
        context.clip(using: .evenOdd)
        context.translateBy(x: 0, y: 0.6)
        context.addPath(path)
        context.setFillColor(CGColor(gray: 1, alpha: 0.75))
        context.fillPath()
        context.restoreGState()

        context.addPath(path)
        context.setFillColor(CGColor(gray: 0, alpha: 0.08))
        context.fillPath()
        drawInnerShadow(path, offsetY: 0.8, blur: 1.2, color: CGColor(gray: 0, alpha: 0.24), in: context)
    }

    /// 凸起的竖条：底部一点投影，上半部分一层渐隐的白色高光。
    private static func drawRaisedSegment(_ path: CGPath, in segment: CGRect, fill: CGColor, context: CGContext) {
        context.saveGState()
        DropShadow(offsetY: 0.5, blur: 0.8, alpha: 0.3).apply(to: context)
        context.addPath(path)
        context.setFillColor(fill)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(path)
        context.clip()
        let gloss = gradient([CGColor(gray: 1, alpha: 0.45), CGColor(gray: 1, alpha: 0)], locations: [0, 1])
        context.drawLinearGradient(gloss, start: CGPoint(x: segment.midX, y: segment.minY), end: CGPoint(x: segment.midX, y: segment.midY), options: [])
        context.restoreGState()
    }

    // MARK: - 工具

    /// macOS 图标的连续圆角（超椭圆）形状。
    private static func squircle(_ rect: CGRect, cornerRadius: CGFloat) -> CGPath {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect).cgPath
    }

    /// 在 path 内侧画内阴影：填充 path 外面的区域，只留下落进 path 里的阴影。
    /// `offsetY` 为正时阴影向下偏，落在上边缘内侧；为负时落在下边缘内侧。颜色用白色即为内高光。
    private static func drawInnerShadow(_ path: CGPath, offsetY: CGFloat, blur: CGFloat, color: CGColor, in context: CGContext) {
        let spread = blur + abs(offsetY) + 1
        context.saveGState()
        context.addPath(path)
        context.clip()
        DropShadow(offsetY: offsetY, blur: blur, color: color).apply(to: context)
        context.addRect(path.boundingBoxOfPath.insetBy(dx: -spread, dy: -spread))
        context.addPath(path)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fillPath(using: .evenOdd)
        context.restoreGState()
    }

    private static func gradient(_ colors: [CGColor], locations: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations)!
    }
}

/// 投影参数。`offsetY` 按画布方向计，正值向下。
private struct DropShadow {
    let offsetY: CGFloat
    let blur: CGFloat
    let color: CGColor

    init(offsetY: CGFloat, blur: CGFloat, alpha: CGFloat) {
        self.init(offsetY: offsetY, blur: blur, color: CGColor(gray: 0, alpha: alpha))
    }

    init(offsetY: CGFloat, blur: CGFloat, color: CGColor) {
        self.offsetY = offsetY
        self.blur = blur
        self.color = color
    }

    /// CoreGraphics 的阴影偏移不受画布翻转影响，y 轴仍然向上，所以取反。
    func apply(to context: CGContext) {
        context.setShadow(offset: CGSize(width: 0, height: -offsetY), blur: blur, color: color)
    }
}

/// 底部进度条组的竖向尺寸。副条越多，主条越矮，使整组高度变化不大。
private struct BarLayout {
    let primaryHeight: CGFloat
    let companionHeight: CGFloat
    let gap: CGFloat
    let companionCount: Int
    let bottomMargin: CGFloat = 13

    static func forCompanionCount(_ count: Int) -> BarLayout {
        switch count {
        case 0: BarLayout(primaryHeight: 12.5, companionHeight: 0, gap: 0, companionCount: 0)
        case 1: BarLayout(primaryHeight: 11.5, companionHeight: 4.6, gap: 4.2, companionCount: 1)
        default: BarLayout(primaryHeight: 10.5, companionHeight: 4, gap: 3.4, companionCount: 2)
        }
    }

    var totalHeight: CGFloat {
        primaryHeight + CGFloat(companionCount) * (gap + companionHeight)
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
