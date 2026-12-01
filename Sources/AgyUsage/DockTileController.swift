import AppKit

/// 把额度画到 Dock 图标上。应用不在 Dock 显示时也照常更新，切换到 Dock 显示后立即可用。
@MainActor
final class DockTileController {
    private let store: QuotaStore
    private let tileView = DockTileView(frame: NSRect(x: 0, y: 0, width: 128, height: 128))
    private var settingsObservations: [NSKeyValueObservation] = []

    init(store: QuotaStore) {
        self.store = store
        observeStore()
        // 回调可能不在主线程。
        settingsObservations = [
            UserDefaults.standard.observe(\.menuBarBucket) { [weak self] _, _ in
                Task { @MainActor in self?.refresh() }
            },
            UserDefaults.standard.observe(\.showThirdParty) { [weak self] _, _ in
                Task { @MainActor in self?.refresh() }
            },
        ]
        // 切换显示器或分辨率后，Dock 会重新取图标，这时要重画。
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    /// 应用切换为在 Dock 显示后调用。切换时系统把 Dock 图标重置为应用图标文件，
    /// 所以要重新设置内容视图；切换在下一轮事件循环才完全生效，因此下一轮再刷新一次。
    func attach() {
        bind()
        Task { @MainActor in self.bind() }
    }

    private func bind() {
        NSApp.dockTile.contentView = tileView
        refresh()
    }

    private func refresh() {
        let selectedID = UserDefaults.standard.menuBarBucket ?? MenuBarBucket.defaultID
        let model = makeDockIconModel(groups: store.groups, selectedID: selectedID, showThirdParty: UserDefaults.standard.showThirdParty)
        tileView.mode = model.map(DockIconMode.live) ?? .empty
        NSApp.dockTile.display()
    }

    // 同 StatusItemController.observeStore：onChange 在值改变之前触发，且只触发一次。
    private func observeStore() {
        withObservationTracking {
            _ = store.groups
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.refresh()
                self?.observeStore()
            }
        }
    }
}
