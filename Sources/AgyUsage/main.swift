import AppKit

// 菜单栏应用：没有窗口场景，只有一个状态栏按钮和它的弹出面板。
let app = NSApplication.shared
let controller = StatusItemController(store: QuotaStore())
app.run()
