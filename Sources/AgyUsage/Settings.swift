import Foundation

/// 设置项在 UserDefaults 中的键。面板用 @AppStorage 读写，其他地方用 KVO 监听。
enum SettingsKey {
    static let showInMenuBar = "showInMenuBar"
    static let showInDock = "showInDock"
    static let showThirdParty = "showThirdParty"
}

/// 钩子脚本 refresh-quota.sh 用 `defaults read` 读取这个值，决定两次查询的最小间隔。应用本身不用它。
enum RefreshInterval {
    static let defaultsKey = "refreshIntervalMinutes"
    static let defaultMinutes = 5
    static let choices = [5, 15, 30, 60]
}

// UserDefaults 不参与 Observation，所以用 KVO 监听设置；用 `defaults write` 从外部修改也会收到。
// KVO 的键路径必须与 UserDefaults 的键同名。
extension UserDefaults {
    @objc dynamic var menuBarBucket: String? { string(forKey: MenuBarBucket.defaultsKey) }
    @objc dynamic var showInMenuBar: Bool { bool(forKey: SettingsKey.showInMenuBar) }
    @objc dynamic var showInDock: Bool { bool(forKey: SettingsKey.showInDock) }
    @objc dynamic var showThirdParty: Bool { bool(forKey: SettingsKey.showThirdParty) }
}
