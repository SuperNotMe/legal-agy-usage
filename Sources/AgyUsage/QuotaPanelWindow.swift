import AppKit
import SwiftUI

/// 承载额度面板的无边框透明窗口。圆角背景由 SwiftUI 自己画，窗口阴影随内容形状生成。
final class QuotaPanelWindow: NSPanel {
    var onClose: (() -> Void)?

    /// 面板左上角的位置；内容高度变化时保持这个点不动，面板只向下伸缩。
    private var topLeft = NSPoint.zero

    init(rootView: some View) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        isReleasedWhenClosed = false

        // 窗口尺寸跟随 SwiftUI 内容。
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = .preferredContentSize
        contentViewController = hostingController
    }

    // 无边框窗口默认不能成为 key window；成为 key 后 Esc 和 ⌘Q 才生效。
    override var canBecomeKey: Bool { true }

    // Esc
    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func close() {
        super.close()
        onClose?()
    }

    /// 在菜单栏按钮下方弹出。`buttonWindow` 是承载按钮的窗口。
    func show(below buttonWindow: NSWindow) {
        let gap: CGFloat = 6
        let buttonFrame = buttonWindow.frame
        let visibleFrame = buttonWindow.screen?.visibleFrame ?? .infinite
        // 与按钮左对齐；超出屏幕右侧时向左移。
        topLeft = NSPoint(x: min(buttonFrame.minX, visibleFrame.maxX - frame.width - gap), y: buttonFrame.minY - gap)
        setFrame(frame, display: false)
        makeKeyAndOrderFront(nil)
    }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        let size = frameRect.size
        super.setFrame(NSRect(origin: NSPoint(x: topLeft.x, y: topLeft.y - size.height), size: size), display: flag)
        // 透明窗口的阴影按内容形状计算，尺寸变化后要重新生成。
        invalidateShadow()
    }
}
