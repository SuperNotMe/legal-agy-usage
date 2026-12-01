import AppKit

/// 菜单栏按钮（Gemini logo + 百分比），点击后弹出额度面板。
@MainActor
final class StatusItemController {
    private let store: QuotaStore
    private let panel: QuotaPanelWindow
    private var statusItem: NSStatusItem?
    private var menuBarBucketObservation: NSKeyValueObservation?

    init(store: QuotaStore, panel: QuotaPanelWindow) {
        self.store = store
        self.panel = panel
        observeStore()
        // 回调可能不在主线程。
        menuBarBucketObservation = UserDefaults.standard.observe(\.menuBarBucket) { [weak self] _, _ in
            Task { @MainActor in self?.updateTitle() }
        }
    }

    /// 显示或移除菜单栏按钮。
    func setVisible(_ visible: Bool) {
        if visible, statusItem == nil {
            statusItem = makeStatusItem()
            updateTitle()
        } else if !visible, let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    private func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let button = item.button!
        let logo = GeminiLogo.template
        logo.size = NSSize(width: 15, height: 15)
        button.image = logo
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(togglePanel)
        return item
    }

    private func updateTitle() {
        let selectedID = UserDefaults.standard.menuBarBucket ?? MenuBarBucket.defaultID
        statusItem?.button?.title = menuBarText(store.groups, selectedID: selectedID)
    }

    // 额度数据变化时更新按钮文字。onChange 在值改变之前触发，且只触发一次，
    // 所以推迟到下一轮再读新值，并重新登记。
    private func observeStore() {
        withObservationTracking {
            _ = store.groups
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.updateTitle()
                self?.observeStore()
            }
        }
    }

    @objc private func togglePanel() {
        if panel.isVisible {
            panel.close()
        } else if let buttonWindow = statusItem?.button?.window {
            panel.show(below: buttonWindow)
        }
    }
}
