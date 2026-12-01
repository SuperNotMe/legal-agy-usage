import AppKit

/// 持有额度数据、共享面板、菜单栏按钮和 Dock 图标，并按设置决定应用显示在菜单栏、Dock 或两处。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = QuotaStore()
    private lazy var panel = QuotaPanelWindow(rootView: QuotaPanel(store: store))
    private lazy var statusItem = StatusItemController(store: store, panel: panel)
    private lazy var dockTile = DockTileController(store: store)
    private var presenceObservations: [NSKeyValueObservation] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        applyPresence()
        // 回调可能不在主线程。
        presenceObservations = [
            UserDefaults.standard.observe(\.showInMenuBar) { [weak self] _, _ in
                Task { @MainActor in self?.applyPresence() }
            },
            UserDefaults.standard.observe(\.showInDock) { [weak self] _, _ in
                Task { @MainActor in self?.applyPresence() }
            },
        ]
    }

    private func applyPresence() {
        let defaults = UserDefaults.standard
        let presence = DisplayPresence.normalized(menuBar: defaults.showInMenuBar, dock: defaults.showInDock)
        // 外部用 `defaults write` 把两项都关掉时，写回实际生效的值，面板里的开关才与实际一致。
        if presence != DisplayPresence(menuBar: defaults.showInMenuBar, dock: defaults.showInDock) {
            defaults.set(presence.menuBar, forKey: SettingsKey.showInMenuBar)
            defaults.set(presence.dock, forKey: SettingsKey.showInDock)
        }

        statusItem.setVisible(presence.menuBar)
        let policy: NSApplication.ActivationPolicy = presence.dock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if presence.dock { dockTile.attach() }
    }

    // 退出时终止还在运行的 agy。
    func applicationWillTerminate(_ notification: Notification) {
        store.stop()
    }

    // 关闭面板不退出应用。
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // 点击 Dock 图标：打开或关闭面板。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if panel.isVisible {
            panel.close()
        } else if !panel.wasJustClosedByOutsideClick {
            panel.showFromDock()
        }
        return false
    }

    // macOS 27 默认隐藏菜单项图标，所以菜单项只用文字。系统会自动加上「退出」等项。
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let defaults = UserDefaults.standard
        let menu = NSMenu()
        menu.autoenablesItems = false // 否则菜单按 target/action 自动启用所有项，下面的 isEnabled 不生效。
        menu.addItem(menuItem(panel.isVisible ? "隐藏额度面板" : "打开额度面板", action: #selector(togglePanelFromDockMenu)))
        // 正在刷新时置灰：没有 action 的菜单项，系统才会显示为禁用。
        let refreshItem = menuItem("立即刷新", action: store.isRefreshing ? nil : #selector(refreshQuota))
        refreshItem.isEnabled = !store.isRefreshing
        menu.addItem(refreshItem)
        menu.addItem(.separator())

        // 两处只剩一处显示时，禁用它的开关，避免应用无处可见。
        let canToggleMenuBar = defaults.showInDock
        let menuBarItem = menuItem("在菜单栏显示", action: canToggleMenuBar ? #selector(toggleMenuBar) : nil, isOn: defaults.showInMenuBar)
        menuBarItem.isEnabled = canToggleMenuBar
        menu.addItem(menuBarItem)
        let canToggleDock = defaults.showInMenuBar
        let dockItem = menuItem("在 Dock 显示", action: canToggleDock ? #selector(toggleDock) : nil, isOn: defaults.showInDock)
        dockItem.isEnabled = canToggleDock
        menu.addItem(dockItem)
        menu.addItem(menuItem("显示 Claude / GPT", action: #selector(toggleThirdParty), isOn: defaults.showThirdParty))

        let currentInterval = defaults.integer(forKey: RefreshInterval.defaultsKey)
        let intervals = NSMenu()
        for minutes in RefreshInterval.choices {
            let item = menuItem("\(minutes) 分钟", action: #selector(setRefreshInterval), isOn: minutes == currentInterval)
            item.tag = minutes
            intervals.addItem(item)
        }
        let intervalItem = NSMenuItem(title: "刷新间隔", action: nil, keyEquivalent: "")
        intervalItem.submenu = intervals
        menu.addItem(intervalItem)
        return menu
    }

    private func menuItem(_ title: String, action: Selector?, isOn: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = action == nil ? nil : self
        item.state = isOn ? .on : .off
        return item
    }

    @objc private func togglePanelFromDockMenu() {
        if panel.isVisible {
            panel.close()
        } else {
            panel.showFromDock()
        }
    }

    @objc private func refreshQuota() {
        store.refresh()
    }

    // 只修改设置；KVO 回调负责应用到界面。
    @objc private func toggleMenuBar() {
        UserDefaults.standard.set(!UserDefaults.standard.showInMenuBar, forKey: SettingsKey.showInMenuBar)
    }

    @objc private func toggleDock() {
        UserDefaults.standard.set(!UserDefaults.standard.showInDock, forKey: SettingsKey.showInDock)
    }

    @objc private func toggleThirdParty() {
        UserDefaults.standard.set(!UserDefaults.standard.showThirdParty, forKey: SettingsKey.showThirdParty)
    }

    @objc private func setRefreshInterval(_ sender: NSMenuItem) {
        UserDefaults.standard.set(sender.tag, forKey: RefreshInterval.defaultsKey)
    }
}
