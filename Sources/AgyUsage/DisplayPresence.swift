import Foundation

/// 应用显示在哪里：菜单栏、Dock，或两处都显示。
struct DisplayPresence: Equatable {
    var menuBar: Bool
    var dock: Bool

    /// 两处都不显示时，用户就找不到应用了，所以这时只显示在菜单栏。
    static func normalized(menuBar: Bool, dock: Bool) -> DisplayPresence {
        menuBar || dock ? DisplayPresence(menuBar: menuBar, dock: dock) : DisplayPresence(menuBar: true, dock: false)
    }
}

// MARK: - Dock 图标的显示值

/// 主进度条的颜色档位，按剩余百分比划分。
enum DockTone: Equatable {
    case healthy // > 20%
    case warning // 11…20%
    case critical // 0…10%

    init(percent: Int) {
        self = switch percent {
        case ...10: .critical
        case ...20: .warning
        default: .healthy
        }
    }
}

/// 主进度条下方的细进度条。
struct DockCompanionBar: Equatable {
    enum Source: Equatable {
        case gemini // 另一个 Gemini 窗口
        case thirdParty // Claude / GPT
    }

    let source: Source
    let percent: Int
}

/// Dock 图标显示的额度。主额度与菜单栏相同，即面板中眼睛按钮点亮的那一项。
struct DockIconModel: Equatable {
    let windowTag: String // 例：5 Hour、Week
    let percent: Int
    let companions: [DockCompanionBar] // 最多 2 条：先 Gemini，后 Claude / GPT

    var tone: DockTone { DockTone(percent: percent) }
}

/// Dock 图标画什么。
enum DockIconMode: Equatable {
    case live(DockIconModel)
    case empty // 没有 Gemini 百分比数据
    case appIcon // 应用图标文件，应用未运行时 Dock 和 Finder 显示它
}

/// 没有 Gemini 百分比数据时返回 nil。
func makeDockIconModel(groups: [QuotaGroup], selectedID: String, showThirdParty: Bool) -> DockIconModel? {
    guard let primary = menuBarRow(groups, selectedID: selectedID), let percent = primary.percent else { return nil }

    var companions: [DockCompanionBar] = []
    let otherGemini = menuBarCandidates(groups).filter { $0.id != primary.id }
    if let lowest = lowestPercent(otherGemini) {
        companions.append(DockCompanionBar(source: .gemini, percent: lowest))
    }
    let thirdParty = groups.first { $0.prefix == GroupPrefix.thirdParty }?.rows ?? []
    if showThirdParty, let lowest = lowestPercent(thirdParty) {
        companions.append(DockCompanionBar(source: .thirdParty, percent: lowest))
    }
    return DockIconModel(windowTag: dockWindowTag(primary.id), percent: percent, companions: companions)
}

/// 例：gemini-5h → 5 Hour，gemini-weekly → Week，gemini-pro → PRO（未知窗口取名称前 5 个字符，大写）。
func dockWindowTag(_ id: String) -> String {
    if id.hasSuffix("-5h") { return "5 Hour" }
    if id.hasSuffix("-daily") { return "Day" }
    if id.hasSuffix("-weekly") { return "Week" }
    if id.hasSuffix("-monthly") { return "Month" }
    let window = id.split(separator: "-", maxSplits: 1).last ?? Substring(id)
    return String(window.prefix(5)).uppercased()
}

/// 胶囊进度条填充部分的宽度。0% 不填充；大于 0% 时至少是一个圆点（宽度等于条高），避免看起来像已用完。
func barFillWidth(percent: Int, totalWidth: Double, height: Double) -> Double {
    guard percent > 0 else { return 0 }
    let width = totalWidth * Double(min(percent, 100)) / 100
    return max(width, height)
}

private func lowestPercent(_ rows: [QuotaRow]) -> Int? {
    rows.compactMap(\.percent).min()
}
