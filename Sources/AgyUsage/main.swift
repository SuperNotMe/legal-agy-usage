import AppKit

// `AgyUsage --render-app-icon <目录>`：构建脚本用它导出应用图标的全套 PNG，导出后退出。
let arguments = CommandLine.arguments
if let index = arguments.firstIndex(of: "--render-app-icon"), index + 1 < arguments.count {
    do {
        try DockIconRenderer.writeAppIconSet(to: URL(fileURLWithPath: arguments[index + 1]))
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("导出应用图标失败：\(error)\n".utf8))
        exit(1)
    }
}

UserDefaults.standard.register(defaults: [
    SettingsKey.showInMenuBar: true,
    SettingsKey.showInDock: true,
    RefreshInterval.defaultsKey: RefreshInterval.defaultMinutes,
])

// 没有窗口场景：只有菜单栏按钮、Dock 图标和它们共用的弹出面板。
let app = NSApplication.shared
let delegate = AppDelegate() // app.delegate 是弱引用，这里保持强引用。
app.delegate = delegate
app.run()
