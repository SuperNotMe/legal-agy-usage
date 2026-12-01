import Foundation

// 额度的数据模型，`agy -p "/usage"` 输出的解析，以及把额度变成界面显示值的纯函数。
// 应用把最近一次拉取的结果存成额度文件（见 QuotaStore），下次启动时先用它显示。

/// 一项额度。`remaining_fraction` 和 `remaining_amount` 二选一；没有 `reset_time` 时按未使用计。
struct QuotaEntry: Codable {
    var remainingFraction: Double?
    var remainingAmount: Double?
    var resetTime: String?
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
        case fraction(Double) // remaining_fraction 原值，0…1
        case amount(String) // 只有 remaining_amount，显示原值
    }

    let id: String // bucket ID，例：gemini-weekly
    let window: String // 例：周额度
    let remaining: Remaining
    let resetText: String? // 例：6天8小时后重置；未使用时没有

    /// 进度条和菜单栏数字用的整数百分比；只有 remaining_amount 时没有。
    var percent: Int? {
        switch remaining {
        case .unused: 100
        case .fraction(let fraction): toPercent(fraction)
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
struct QuotaFile: Codable {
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

/// 生成额度文件的内容；`updatedAt` 精确到秒。
func encodeQuotaFile(quota: [String: QuotaEntry], updatedAt: Date) -> Data? {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys // 文件内容稳定，便于人读。
    return try? encoder.encode(QuotaFile(updatedAt: updatedAt.formatted(.iso8601), quota: quota))
}

/// 解析 `agy -p "/usage" --output-format json` 的输出，返回以 bucket ID 为键的额度。
/// `status` 不是 SUCCESS、缺少 `command.data.groups` 或内容无法解析时返回 nil。
func parseUsageOutput(_ data: Data) -> [String: QuotaEntry]? {
    guard let output = try? JSONDecoder().decode(UsageOutput.self, from: data),
          output.status == "SUCCESS",
          let groups = output.command?.data?.groups
    else { return nil }
    let buckets = groups.flatMap(\.buckets)
    return Dictionary(buckets.map { ($0.id, $0.entry) }, uniquingKeysWith: { _, last in last })
}

/// `agy -p "/usage"` 的 JSON 输出。只解析用到的字段，分组名等其他字段忽略。
private struct UsageOutput: Decodable {
    var status: String
    var command: Command?

    struct Command: Decodable {
        var data: Payload?
    }

    struct Payload: Decodable {
        var groups: [Group]?
    }

    struct Group: Decodable {
        var buckets: [Bucket]
    }

    /// bucket 的字段与 QuotaEntry 相同，另有 `id`。
    struct Bucket: Decodable {
        enum CodingKeys: String, CodingKey { case id }

        var id: String
        var entry: QuotaEntry

        init(from decoder: Decoder) throws {
            id = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .id)
            entry = try QuotaEntry(from: decoder)
        }
    }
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

/// 菜单栏显示哪一项额度。值存在 UserDefaults，面板用 @AppStorage 读写。
enum MenuBarBucket {
    static let defaultsKey = "menuBarBucket"
    static let defaultID = "gemini-5h"
}

/// 可以显示在菜单栏的额度：Gemini 分组里有百分比的行。菜单栏图标是 Gemini logo，所以只取 Gemini。
func menuBarCandidates(_ groups: [QuotaGroup]) -> [QuotaRow] {
    groups.first { $0.prefix == GroupPrefix.gemini }?.rows.filter { $0.percent != nil } ?? []
}

/// 菜单栏显示的额度：选中的额度；选中的额度不在数据中时，取剩余最低的 Gemini 额度。
func menuBarRow(_ groups: [QuotaGroup], selectedID: String) -> QuotaRow? {
    let candidates = menuBarCandidates(groups)
    // 候选行都有百分比，`?? 0` 不会生效。
    return candidates.first { $0.id == selectedID } ?? candidates.min { ($0.percent ?? 0) < ($1.percent ?? 0) }
}

/// 菜单栏数字：整数百分比；没有数据时显示 —。
func menuBarText(_ groups: [QuotaGroup], selectedID: String) -> String {
    menuBarRow(groups, selectedID: selectedID)?.percent.map { "\($0)%" } ?? "—"
}

private func makeRow(id: String, entry: QuotaEntry, now: Date) -> QuotaRow {
    let window = windowLabel(id)

    // reset_time 为 1970-01-01、已过期或缺失，都表示额度已重置、当前窗口尚未使用。
    guard let resetAt = entry.resetTime.flatMap({ try? Date($0, strategy: .iso8601) }), resetAt > now else {
        return QuotaRow(id: id, window: window, remaining: .unused, resetText: nil)
    }

    let remaining: QuotaRow.Remaining = if let fraction = entry.remainingFraction {
        .fraction(fraction)
    } else {
        .amount(entry.remainingAmount?.formatted(.number.grouping(.never)) ?? "—")
    }
    return QuotaRow(id: id, window: window, remaining: remaining, resetText: resetCountdown(from: now, to: resetAt))
}

// 向下取整前加一个极小的容差，避免浮点误差：0.57 * 100 = 56.99999999999999。
func toPercent(_ fraction: Double) -> Int {
    Int((fraction * 100 + 1e-9).rounded(.down))
}

/// 面板用的百分比，向下截断到两位小数，始终显示两位。例：0.9816998 → 98.16%，1 → 100.00%。
/// 容差同 toPercent：0.57 * 10000 = 5699.999999999999。
func toPercentText(_ fraction: Double) -> String {
    let hundredths = (fraction * 10000 + 1e-6).rounded(.down)
    return String(format: "%.2f%%", hundredths / 100)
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
