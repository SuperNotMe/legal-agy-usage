import AppKit
import SwiftUI

/// 承载额度面板的无边框透明窗口。圆角背景由 SwiftUI 自己画，窗口阴影随内容形状生成。
/// 菜单栏按钮和 Dock 图标共用这一个面板。
final class QuotaPanelWindow: NSPanel {
    /// 内容高度变化时保持不动的角：从菜单栏弹出时是左上角，面板向下伸缩；从底部 Dock 弹出时是左下角，面板向上伸缩。
    private enum Anchor {
        case topLeft(NSPoint)
        case bottomLeft(NSPoint)
    }

    private static let gap: CGFloat = 6

    private var anchor = Anchor.topLeft(.zero)
    private var anchorBounds: NSRect?
    private var outsideClickMonitor: Any?
    /// 点在这个区域内不关闭面板，由弹出面板的按钮自己处理。
    private var clickThroughFrame: NSRect?
    private var closedByOutsideClickAt = Date.distantPast

    init(rootView: some View) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        isReleasedWhenClosed = false
        // 面板是固定的浅色玻璃风格，不跟随系统深色模式。
        appearance = NSAppearance(named: .aqua)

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
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }

    /// 面板打开时点击 Dock 图标，全局点击监听先关闭面板，系统随后才通知应用 Dock 图标被点击。
    /// 这时不应再打开面板，否则点击 Dock 图标永远关不掉面板。
    var wasJustClosedByOutsideClick: Bool {
        Date.now.timeIntervalSince(closedByOutsideClickAt) < 0.5
    }

    /// 在菜单栏按钮下方弹出。`buttonWindow` 是承载按钮的窗口。
    func show(below buttonWindow: NSWindow) {
        let buttonFrame = buttonWindow.frame
        let visibleFrame = buttonWindow.screen?.visibleFrame ?? .infinite
        let size = currentPanelSize()
        // 与按钮左对齐；超出屏幕右侧时向左移。
        anchor = .topLeft(NSPoint(x: min(buttonFrame.minX, visibleFrame.maxX - size.width - Self.gap), y: buttonFrame.minY - Self.gap))
        anchorBounds = buttonWindow.screen?.visibleFrame.insetBy(dx: Self.gap, dy: Self.gap)
        present(clickThroughFrame: buttonFrame)
    }

    /// 在鼠标所在屏幕的 Dock 旁弹出，靠近鼠标位置，不超出屏幕可用区域。
    func showFromDock() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let visible = screen.visibleFrame.insetBy(dx: Self.gap, dy: Self.gap)
        let size = currentPanelSize()
        let x = clamp(mouse.x - size.width / 2, visible.minX, visible.maxX - size.width)
        let top = clamp(mouse.y + size.height / 2, visible.minY + size.height, visible.maxY)

        // Dock 在哪一边，可用区域的那一边就比屏幕内缩；Dock 自动隐藏时按底部处理。
        anchor = if screen.visibleFrame.minX > screen.frame.minX {
            .topLeft(NSPoint(x: visible.minX, y: top))
        } else if screen.visibleFrame.maxX < screen.frame.maxX {
            .topLeft(NSPoint(x: visible.maxX - size.width, y: top))
        } else {
            .bottomLeft(NSPoint(x: x, y: visible.minY))
        }
        anchorBounds = visible
        present(clickThroughFrame: nil)
    }

    private func currentPanelSize() -> NSSize {
        if frame.size.width > 0 && frame.size.height > 0 { return frame.size }
        layoutIfNeeded()
        return contentViewController?.view.fittingSize ?? frame.size
    }

    private func present(clickThroughFrame: NSRect?) {
        self.clickThroughFrame = clickThroughFrame
        setFrame(NSRect(origin: frame.origin, size: currentPanelSize()), display: true)
        makeKeyAndOrderFront(nil)
        // 点击本应用以外的任何地方都关闭面板。
        outsideClickMonitor = outsideClickMonitor ?? NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closeOnOutsideClick() }
        }
    }

    private func closeOnOutsideClick() {
        if let clickThroughFrame, clickThroughFrame.contains(NSEvent.mouseLocation) { return }
        closedByOutsideClickAt = .now
        close()
    }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        let size = frameRect.size
        var origin = switch anchor {
        case .topLeft(let point): NSPoint(x: point.x, y: point.y - size.height)
        case .bottomLeft(let point): point
        }
        // 内容高度或宽度变化后仍约束在屏幕可用区域内，防止贴边弹出时滑出屏幕。
        if let bounds = anchorBounds {
            origin.x = clamp(origin.x, bounds.minX, max(bounds.minX, bounds.maxX - size.width))
            origin.y = clamp(origin.y, bounds.minY, max(bounds.minY, bounds.maxY - size.height))
        }
        super.setFrame(NSRect(origin: origin, size: size), display: flag)
        // 透明窗口的阴影按内容形状计算，尺寸变化后要重新生成。
        invalidateShadow()
    }
}

private func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
    min(max(value, lower), upper)
}
