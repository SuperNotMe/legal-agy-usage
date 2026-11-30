import Foundation

// 额度文件的模型，以及把它变成界面显示值的纯函数。
// 文件由 agy 的 statusLine（scripts/statusline.sh）和钩子（scripts/refresh-quota.sh）写入；应用只读它。

/// 文件里的一项额度。`remaining_fraction` 和 `remaining_amount` 二选一。
struct QuotaEntry: Decodable {
    var remainingFraction: Double?
    var remainingAmount: Double?
    var resetTime: String
    var disabled: Bool?

    enum CodingKeys: String, CodingKey {
        case remainingFraction = "remaining_fraction"
        case remainingAmount = "remaining_amount"
        case resetTime = "reset_time"
        case disabled
    }
}

struct QuotaRow: Identifiable, Equatable {
    enum Remaining: Equatable {
        case unused // 当前窗口还没开始计时，按 100% 计
        case percent(Int)
        case amount(String) // 只有 remaining_amount，显示原值
    }

    let id: String // bucket ID，例：gemini-weekly
    let window: String // 例：周额度
    let remaining: Remaining
    let resetText: String? // 例：6天8小时后重置；未使用时没有

    /// 进度条和菜单栏数字用的百分比；只有 remaining_amount 时没有。
    var percent: Int? {
        switch remaining {
        case .unused: 100
        case .percent(let percent): percent
        case .amount: nil
        }
    }
}

struct QuotaGroup: Identifiable, Equatable {
    let prefix: String // bucket ID 的第一段，例：gemini
    let title: String
    let rows: [QuotaRow]

    var id: String { prefix }
}

enum GroupPrefix {
    static let gemini = "gemini"
    static let thirdParty = "3p"
}

// 已知分组，顺序即显示顺序；未知前缀排在后面，组名用前缀原文。
private let knownGroups = [
    (prefix: GroupPrefix.gemini, title: "Gemini"),
    (prefix: GroupPrefix.thirdParty, title: "Claude / GPT"),
]

/// 额度文件。只解析用到的字段，其他字段（例：`source`、`plan_tier`）忽略。
struct QuotaFile: Decodable {
    var updatedAt: String?
    var quota: [String: QuotaEntry]

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case quota
    }
}

/// 内容无法解析时返回 nil。
func parseQuotaFile(_ data: Data) -> QuotaFile? {
    try? JSONDecoder().decode(QuotaFile.self, from: data)
}

func buildGroups(_ quota: [String: QuotaEntry], now: Date) -> [QuotaGroup] {
    // 字典没有顺序，组内按 ID 排序，保证每次显示一致。
    let rows = quota
        .filter { $0.value.disabled != true }
        .sorted { $0.key < $1.key }
        .map { makeRow(id: $0.key, entry: $0.value, now: now) }
    let rowsByPrefix = Dictionary(grouping: rows) { String($0.id.prefix { $0 != "-" }) }

    let knownPrefixes = knownGroups.map(\.prefix)
    let unknownPrefixes = rowsByPrefix.keys.filter { !knownPrefixes.contains($0) }.sorted()
    return (knownPrefixes + unknownPrefixes).compactMap { prefix in
        guard let rows = rowsByPrefix[prefix] else { return nil }
        let title = knownGroups.first { $0.prefix == prefix }?.title ?? prefix
        return QuotaGroup(prefix: prefix, title: title, rows: rows)
    }
}

func visibleGroups(_ groups: [QuotaGroup], showThirdParty: Bool) -> [QuotaGroup] {
    groups.filter { showThirdParty || $0.prefix != GroupPrefix.thirdParty }
}

/// 菜单栏数字：所有 Gemini 额度里最低的剩余百分比；没有数据时显示 —。
func menuBarText(_ groups: [QuotaGroup]) -> String {
    let percents = groups.first { $0.prefix == GroupPrefix.gemini }?.rows.compactMap(\.percent) ?? []
    return percents.min().map { "\($0)%" } ?? "—"
}

private func makeRow(id: String, entry: QuotaEntry, now: Date) -> QuotaRow {
    let window = windowLabel(id)

    // reset_time 为 1970-01-01 或已过期，都表示额度已重置、当前窗口尚未使用。
    guard let resetAt = try? Date(entry.resetTime, strategy: .iso8601), resetAt > now else {
        return QuotaRow(id: id, window: window, remaining: .unused, resetText: nil)
    }

    let remaining: QuotaRow.Remaining = if let fraction = entry.remainingFraction {
        .percent(toPercent(fraction))
    } else {
        .amount(entry.remainingAmount?.formatted(.number.grouping(.never)) ?? "—")
    }
    return QuotaRow(id: id, window: window, remaining: remaining, resetText: resetCountdown(from: now, to: resetAt))
}

// 向下取整前加一个极小的容差，避免浮点误差：0.57 * 100 = 56.99999999999999。
func toPercent(_ fraction: Double) -> Int {
    Int((fraction * 100 + 1e-9).rounded(.down))
}

private func windowLabel(_ id: String) -> String {
    if id.hasSuffix("-weekly") { return "周额度" }
    if id.hasSuffix("-5h") { return "5 小时" }
    return id
}

/// 例：6天8小时后重置、4小时后重置、46分后重置。不足 1 分按 1 分写。
func resetCountdown(from now: Date, to resetAt: Date) -> String {
    let totalMinutes = Int(resetAt.timeIntervalSince(now)) / 60
    let days = totalMinutes / (24 * 60)
    let hours = totalMinutes / 60 % 24
    let minutes = totalMinutes % 60

    if days > 0 { return hours > 0 ? "\(days)天\(hours)小时后重置" : "\(days)天后重置" }
    if hours > 0 { return minutes > 0 ? "\(hours)小时\(minutes)分后重置" : "\(hours)小时后重置" }
    return "\(max(minutes, 1))分后重置"
}

/// 例：刚刚更新、12分钟前更新、3小时前更新、2天前更新。不足 1 分钟（含时钟误差导致的未来时间）写「刚刚更新」。
func updatedAgoText(from updatedAt: Date, now: Date) -> String {
    let minutes = Int(now.timeIntervalSince(updatedAt)) / 60
    if minutes < 1 { return "刚刚更新" }
    if minutes < 60 { return "\(minutes)分钟前更新" }
    if minutes < 24 * 60 { return "\(minutes / 60)小时前更新" }
    return "\(minutes / (24 * 60))天前更新"
}
