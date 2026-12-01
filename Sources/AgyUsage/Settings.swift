import Foundation

/// 设置项在 UserDefaults 中的键。面板用 @AppStorage 读写，其他地方用 KVO 监听。
enum SettingsKey {
    static let showInMenuBar = "showInMenuBar"
    static let showInDock = "showInDock"
    static let showThirdParty = "showThirdParty"
}

/// 应用每隔这么多分钟运行一次 `agy -p "/usage"` 拉取额度。
enum RefreshInterval {
    static let defaultsKey = "refreshIntervalMinutes"
    static let defaultMinutes = 5
    static let choices = [5, 15, 30, 60]

    /// 设置值不在可选项中时（例：用 `defaults write` 写入 1），按默认值计，避免过于频繁地运行 agy。
    static func seconds(minutes: Int) -> TimeInterval {
        TimeInterval((choices.contains(minutes) ? minutes : defaultMinutes) * 60)
    }
}

// UserDefaults 不参与 Observation，所以用 KVO 监听设置；用 `defaults write` 从外部修改也会收到。
// KVO 的键路径必须与 UserDefaults 的键同名。
extension UserDefaults {
    @objc dynamic var menuBarBucket: String? { string(forKey: MenuBarBucket.defaultsKey) }
    @objc dynamic var showInMenuBar: Bool { bool(forKey: SettingsKey.showInMenuBar) }
    @objc dynamic var showInDock: Bool { bool(forKey: SettingsKey.showInDock) }
    @objc dynamic var showThirdParty: Bool { bool(forKey: SettingsKey.showThirdParty) }
    @objc dynamic var refreshIntervalMinutes: Int { integer(forKey: RefreshInterval.defaultsKey) }
}
