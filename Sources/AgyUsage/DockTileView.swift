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
    private static let geminiBlue = rgb(0x4285F4)

    static func draw(_ mode: DockIconMode, in context: CGContext) {
        let shape = squircle(body, cornerRadius: bodyCornerRadius)
        let tone = if case .live(let model) = mode { model.tone } else { DockTone.healthy }

        // 底部阴影
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -2.5), blur: 6, color: CGColor(gray: 0, alpha: 0.36))
        context.addPath(shape)
        context.setFillColor(rgb(0x14171F))
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(shape)
        context.clip()
        drawBackground(in: context, tone: tone, ambientAlpha: ambientAlpha(for: mode))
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

    private static func ambientAlpha(for mode: DockIconMode) -> CGFloat {
        switch mode {
        case .live(let model):
            switch model.tone {
            case .healthy: 0.19
            case .warning: 0.24
            case .critical: 0.28
            }
        case .empty: 0.13
        case .appIcon: 0.20
        }
    }

    private static func drawBackground(in context: CGContext, tone: DockTone, ambientAlpha: CGFloat) {
        let obsidian = gradient([rgb(0x252934), rgb(0x161921), rgb(0x0E1016)], locations: [0, 0.52, 1])
        context.drawLinearGradient(
            obsidian,
            start: CGPoint(x: body.midX, y: body.minY),
            end: CGPoint(x: body.midX, y: body.maxY),
            options: []
        )
        // 左上角环境光与底部进度条背光，颜色随主额度档位变化。
        drawGlow(in: context, color: tone.glow, alpha: ambientAlpha, center: CGPoint(x: body.minX + 20, y: body.minY + 18), radius: 74)
        drawGlow(in: context, color: tone.glow, alpha: 0.12, center: CGPoint(x: body.midX, y: body.maxY - 18), radius: 52)
    }

    private static func drawGlow(in context: CGContext, color: CGColor, alpha: CGFloat, center: CGPoint, radius: CGFloat) {
        let glow = gradient([color.copy(alpha: alpha)!, color.copy(alpha: 0)!], locations: [0, 1])
        context.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    /// 贴边 1 pt 高光内描边，上亮下暗。
    private static func drawRim(in context: CGContext) {
        context.saveGState()
        context.addPath(squircle(body.insetBy(dx: 0.5, dy: 0.5), cornerRadius: bodyCornerRadius - 0.5))
        context.setLineWidth(1)
        context.replacePathWithStrokedPath()
        context.clip()
        let highlight = gradient(
            [CGColor(gray: 1, alpha: 0.24), CGColor(gray: 1, alpha: 0.07), CGColor(gray: 1, alpha: 0.03)],
            locations: [0, 0.45, 1]
        )
        context.drawLinearGradient(
            highlight,
            start: CGPoint(x: body.midX, y: body.minY),
            end: CGPoint(x: body.midX, y: body.maxY),
            options: []
        )
        context.restoreGState()
    }

    // MARK: - 内容

    private static func drawLive(_ model: DockIconModel, in context: CGContext) {
        // 顶行：左侧 Gemini logo，右侧窗口缩写。
        let logoRect = CGRect(x: content.minX, y: body.minY + 10.5, width: 16, height: 16)
        drawLogo(in: logoRect, context: context, glowBlur: 5, glowAlpha: 0.45)
        let tag = NSAttributedString(string: model.windowTag, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: NSColor(white: 1, alpha: 0.54),
            .kern: 0.5,
        ])
        tag.draw(at: CGPoint(x: content.maxX - tag.size().width, y: logoRect.midY - tag.size().height / 2))

        // 中行：主额度数字和 %。三位数（100）字号小一些，并下移以对齐两位数的视觉中心。
        let isFull = model.percent >= 100
        let hasTwoCompanions = model.companions.count >= 2
        let numberFont = NSFont.monospacedDigitSystemFont(ofSize: isFull ? 31 : 35.5, weight: .semibold)
        let percentSignFont = NSFont.systemFont(ofSize: 15, weight: .medium)
        let number = NSAttributedString(string: "\(model.percent)", attributes: [
            .font: numberFont,
            .foregroundColor: NSColor(white: 1, alpha: 0.96),
            .kern: isFull ? -1.2 : -0.8,
        ])
        let percentSign = NSAttributedString(string: "%", attributes: [
            .font: percentSignFont,
            .foregroundColor: NSColor(white: 1, alpha: 0.46),
        ])
        let numberY = body.minY + (hasTwoCompanions ? 25.5 : 28.5) + (isFull ? 2.8 : 0)
        let numberOrigin = CGPoint(x: content.minX - 1, y: numberY)
        number.draw(at: numberOrigin)
        percentSign.draw(at: CGPoint(
            x: numberOrigin.x + number.size().width + 2,
            y: numberY + numberFont.ascender - percentSignFont.ascender - 0.8
        ))

        // 底行：主进度条和伴随条。
        let tone = model.tone
        switch model.companions.count {
        case 0:
            let primary = CGRect(x: content.minX, y: body.maxY - 27.5, width: content.width, height: 14)
            drawSegmentedBar(in: context, rect: primary, percent: model.percent, top: tone.top, bottom: tone.bottom, glow: tone.glow)
        case 1:
            let primary = CGRect(x: content.minX, y: body.maxY - 34, width: content.width, height: 12.5)
            drawSegmentedBar(in: context, rect: primary, percent: model.percent, top: tone.top, bottom: tone.bottom, glow: tone.glow)
            drawCompanion(model.companions[0], in: context, rect: CGRect(x: content.minX, y: primary.maxY + 4.4, width: content.width, height: 4.6))
        default:
            let primary = CGRect(x: content.minX, y: body.maxY - 37.5, width: content.width, height: 10.5)
            drawSegmentedBar(in: context, rect: primary, percent: model.percent, top: tone.top, bottom: tone.bottom, glow: tone.glow)
            let first = CGRect(x: content.minX, y: primary.maxY + 3.8, width: content.width, height: 4)
            drawCompanion(model.companions[0], in: context, rect: first)
            drawCompanion(model.companions[1], in: context, rect: CGRect(x: content.minX, y: first.maxY + 3.2, width: content.width, height: 4))
        }
    }

    private static func drawEmpty(in context: CGContext) {
        drawLogo(in: CGRect(x: body.midX - 14, y: body.minY + 19, width: 28, height: 28), context: context, glowBlur: 7, glowAlpha: 0.35, opacity: 0.92)
        let dash = NSAttributedString(string: "—", attributes: [
            .font: NSFont.systemFont(ofSize: 20, weight: .medium),
            .foregroundColor: NSColor(white: 1, alpha: 0.35),
        ])
        dash.draw(at: CGPoint(x: body.midX - dash.size().width / 2, y: body.minY + 52))
        let bar = CGRect(x: content.minX, y: body.maxY - 24.5, width: content.width, height: 10.5)
        drawSegmentedBar(in: context, rect: bar, percent: 0, top: DockTone.healthy.top, bottom: DockTone.healthy.bottom, emptyAlpha: 0.14)
    }

    /// 应用图标不显示数字，进度条只作装饰。
    private static func drawAppIcon(in context: CGContext) {
        drawLogo(in: CGRect(x: body.midX - 18, y: body.minY + 20.5, width: 36, height: 36), context: context, glowBlur: 9, glowAlpha: 0.5)
        let primary = CGRect(x: content.minX, y: body.maxY - 35, width: content.width, height: 12.5)
        let tone = DockTone.healthy
        drawSegmentedBar(in: context, rect: primary, percent: 78, top: tone.top, bottom: tone.bottom, glow: tone.glow)
        let companion = rgb(0x7FB2FF, alpha: 0.78)
        let companionRect = CGRect(x: content.minX, y: primary.maxY + 4.5, width: content.width, height: 4.6)
        drawSegmentedBar(in: context, rect: companionRect, percent: 92, top: companion, bottom: companion.copy(alpha: 0.8)!, emptyAlpha: 0.10)
    }

    private static func drawLogo(in rect: CGRect, context: CGContext, glowBlur: CGFloat, glowAlpha: CGFloat, opacity: CGFloat = 1) {
        context.saveGState()
        context.setShadow(offset: .zero, blur: glowBlur, color: geminiBlue.copy(alpha: glowAlpha))
        GeminiLogo.color.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity, respectFlipped: true, hints: nil)
        context.restoreGState()
    }

    private static func drawCompanion(_ bar: DockCompanionBar, in context: CGContext, rect: CGRect) {
        let color = switch bar.source {
        case .gemini: rgb(0x7FB2FF, alpha: 0.80)
        case .thirdParty: rgb(0xD97757, alpha: 0.95)
        }
        drawSegmentedBar(in: context, rect: rect, percent: bar.percent, top: color, bottom: color.copy(alpha: 0.82)!, emptyAlpha: 0.10)
    }

    /// 14 根圆角竖条组成的进度条，与面板的 SegmentedBar 同一风格。点亮的竖条为上下渐变色，可带柔和发光。
    private static func drawSegmentedBar(
        in context: CGContext, rect: CGRect, percent: Int,
        top: CGColor, bottom: CGColor, glow: CGColor? = nil, emptyAlpha: CGFloat = 0.13
    ) {
        let count = 14
        let gap: CGFloat = 2.35
        let segmentWidth = (rect.width - gap * CGFloat(count - 1)) / CGFloat(count)
        let radius = min(segmentWidth, rect.height) / 2
        let lit = litSegmentCount(percent: percent, of: count)
        let fill = gradient([top, bottom], locations: [0, 1])

        for index in 0..<count {
            let segment = CGRect(x: rect.minX + CGFloat(index) * (segmentWidth + gap), y: rect.minY, width: segmentWidth, height: rect.height)
            let path = CGPath(roundedRect: segment, cornerWidth: radius, cornerHeight: radius, transform: nil)
            context.saveGState()
            if index < lit {
                if let glow {
                    context.setShadow(offset: .zero, blur: 3.5, color: glow.copy(alpha: 0.45))
                    context.addPath(path)
                    context.setFillColor(bottom)
                    context.fillPath()
                    context.setShadow(offset: .zero, blur: 0, color: nil)
                }
                context.addPath(path)
                context.clip()
                context.drawLinearGradient(fill, start: CGPoint(x: segment.midX, y: segment.minY), end: CGPoint(x: segment.midX, y: segment.maxY), options: [])
            } else {
                context.addPath(path)
                context.setFillColor(CGColor(gray: 1, alpha: emptyAlpha))
                context.fillPath()
            }
            context.restoreGState()
        }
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
    var top: CGColor {
        switch self {
        case .healthy: rgb(0x629EFF)
        case .warning: rgb(0xFBBF24)
        case .critical: rgb(0xF87171)
        }
    }

    var bottom: CGColor {
        switch self {
        case .healthy: rgb(0x3574EC)
        case .warning: rgb(0xE58506)
        case .critical: rgb(0xDC2626)
        }
    }

    var glow: CGColor {
        switch self {
        case .healthy: rgb(0x4285F4)
        case .warning: rgb(0xF59E0B)
        case .critical: rgb(0xEF4444)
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
