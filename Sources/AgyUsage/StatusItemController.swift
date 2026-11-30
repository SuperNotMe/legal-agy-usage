import AppKit
import SwiftUI

/// 菜单栏按钮（Gemini logo + 百分比），点击后弹出额度面板。
@MainActor
final class StatusItemController {
    private let store: QuotaStore
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel: QuotaPanelWindow
    private var outsideClickMonitor: Any?

    init(store: QuotaStore) {
        self.store = store
        panel = QuotaPanelWindow(rootView: QuotaPanel(store: store))
        panel.onClose = { [weak self] in self?.panelDidClose() }

        let button = statusItem.button!
        let logo = GeminiLogo.template
        logo.size = NSSize(width: 15, height: 15)
        button.image = logo
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(togglePanel)
        updateTitle()
    }

    // 数据变化时更新按钮文字；withObservationTracking 只触发一次，所以每次触发后重新登记。
    private func updateTitle() {
        withObservationTracking {
            statusItem.button?.title = menuBarText(store.groups)
        } onChange: {
            Task { @MainActor [weak self] in self?.updateTitle() }
        }
    }

    @objc private func togglePanel() {
        if panel.isVisible {
            panel.close()
            return
        }
        guard let buttonWindow = statusItem.button?.window else { return }
        panel.show(below: buttonWindow)
        // 点击本应用以外的任何地方都关闭面板。
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanelUnlessClickOnButton() }
        }
    }

    // 点击菜单栏按钮本身也会被全局监听收到；这种点击交给 togglePanel 处理，否则面板会先关闭再被重新打开。
    private func closePanelUnlessClickOnButton() {
        if let buttonFrame = statusItem.button?.window?.frame, buttonFrame.contains(NSEvent.mouseLocation) { return }
        panel.close()
    }

    private func panelDidClose() {
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }
}
