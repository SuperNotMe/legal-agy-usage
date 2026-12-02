import Foundation
import Testing
@testable import AgyUsage

private let now = try! Date("2026-11-30T00:00:00Z", strategy: .iso8601)
private let future = "2026-12-01T00:00:00Z"

/// 用 JSON 文本构造分组，同时覆盖 parseQuotaFile。
private func groups(_ quotaJSON: String) -> [QuotaGroup] {
    let file = parseQuotaFile(Data(#"{"quota":{\#(quotaJSON)}}"#.utf8))!
    return buildGroups(file.quota, now: now)
}

private func entry(_ fraction: Double, reset: String = future) -> String {
    #"{"remaining_fraction":\#(fraction),"reset_time":"\#(reset)"}"#
}

@Test func groupsByPrefixInFixedOrder() {
    let result = groups("""
        "zz-weekly":\(entry(0.5)),"3p-5h":\(entry(0.5)),"gemini-weekly":\(entry(0.5)),"gemini-5h":\(entry(0.5))
        """)
    #expect(result.map(\.title) == ["Gemini", "Claude / GPT", "zz"])
    #expect(result[0].rows.map(\.window) == ["5 小时", "周额度"])
}

@Test func unknownWindowUsesRawID() {
    #expect(groups(#""gemini-daily":\#(entry(0.5))"#)[0].rows[0].window == "gemini-daily")
}

@Test func percentToleratesFloatError() {
    #expect(toPercent(0.57) == 57)
    #expect(toPercent(0.9742038) == 97)
    #expect(groups(#""gemini-5h":\#(entry(0.57))"#)[0].rows[0].percent == 57)
}

private let percentTextCases: [(fraction: Double, expected: String)] = [
    (0.57, "57.00%"), // 0.57 * 10000 = 5699.999999999999
    (0.9816998, "98.16%"), // 截断，不四舍五入
    (0.981799, "98.17%"),
    (0.99, "99.00%"),
    (1.0, "100.00%"),
    (0.0001, "0.01%"),
    (0.00009, "0.00%"),
    (0, "0.00%"),
]

@Test(arguments: percentTextCases)
func percentTextTruncatesToTwoDecimals(fraction: Double, expected: String) {
    #expect(toPercentText(fraction) == expected)
}

@Test(arguments: ["1970-01-01T00:00:00Z", "2026-11-29T23:59:00Z"])
func pastResetMeansUnused(reset: String) {
    let row = groups(#""gemini-5h":\#(entry(0.2, reset: reset))"#)[0].rows[0]
    #expect(row.remaining == .unused)
    #expect(row.percent == 100)
    #expect(row.resetText == nil)
}

@Test func disabledEntryIsHidden() {
    let result = groups("""
        "gemini-5h":\(entry(0.5)),"gemini-weekly":{"remaining_fraction":0.1,"reset_time":"\(future)","disabled":true}
        """)
    #expect(result[0].rows.map(\.id) == ["gemini-5h"])
}

@Test func amountOnlyShowsRawValueWithoutPercent() {
    let result = groups("""
        "gemini-5h":\(entry(0.8)),"gemini-credits":{"remaining_amount":42,"reset_time":"\(future)"}
        """)
    let row = result[0].rows.first { $0.id == "gemini-credits" }!
    #expect(row.remaining == .amount("42"))
    #expect(row.percent == nil)
    #expect(menuBarText(result, selectedID: "gemini-credits") == "80%")
}

private let countdownCases: [(seconds: Int, expected: String)] = [
    (6 * 86400 + 8 * 3600 + 59, "6天8小时后重置"),
    (6 * 86400 + 59 * 60, "6天后重置"),
    (4 * 3600 + 46 * 60 + 59, "4小时46分后重置"),
    (4 * 3600 + 30, "4小时后重置"),
    (46 * 60 + 59, "46分后重置"),
    (30, "1分后重置"),
]

@Test(arguments: countdownCases)
func countdown(seconds: Int, expected: String) {
    #expect(resetCountdown(from: now, to: now.addingTimeInterval(TimeInterval(seconds))) == expected)
}

@Test func thirdPartyHiddenUnlessEnabled() {
    let result = groups(#""gemini-5h":\#(entry(0.5)),"3p-5h":\#(entry(0.5)),"zz-5h":\#(entry(0.5))"#)
    #expect(visibleGroups(result, showThirdParty: false).map(\.prefix) == ["gemini", "zz"])
    #expect(visibleGroups(result, showThirdParty: true).map(\.prefix) == ["gemini", "3p", "zz"])
}

private let menuBarData = """
    "gemini-5h":\(entry(0.98)),"gemini-weekly":\(entry(0.9742038)),"3p-5h":\(entry(0.1))
    """

@Test func menuBarShowsSelectedBucket() {
    let result = groups(menuBarData)
    #expect(menuBarText(result, selectedID: "gemini-5h") == "98%")
    #expect(menuBarText(result, selectedID: "gemini-weekly") == "97%")
    #expect(menuBarRow(result, selectedID: "gemini-weekly")?.id == "gemini-weekly")
}

@Test func menuBarShowsUnusedSelectedBucketAsFull() {
    let result = groups("""
        "gemini-5h":\(entry(0.3, reset: "1970-01-01T00:00:00Z")),"gemini-weekly":\(entry(0.5))
        """)
    #expect(menuBarText(result, selectedID: "gemini-5h") == "100%")
}

// 选中的额度不在数据中（含 Claude / GPT 额度，它们不能显示在菜单栏）时，取 Gemini 最低值。
@Test(arguments: ["gemini-daily", "3p-5h"])
func menuBarFallsBackToLowestGemini(selectedID: String) {
    let result = groups(menuBarData)
    #expect(menuBarText(result, selectedID: selectedID) == "97%")
    #expect(menuBarRow(result, selectedID: selectedID)?.id == "gemini-weekly")
}

@Test func menuBarWithoutDataShowsDash() {
    #expect(menuBarText([], selectedID: MenuBarBucket.defaultID) == "—")
    #expect(menuBarText(groups(#""3p-5h":\#(entry(0.5))"#), selectedID: "3p-5h") == "—")
    #expect(menuBarRow([], selectedID: MenuBarBucket.defaultID) == nil)
    #expect(parseQuotaFile(Data("not json".utf8)) == nil)
}

@Test func missingResetTimeMeansUnused() {
    let row = groups(#""gemini-5h":{"remaining_fraction":0.2}"#)[0].rows[0]
    #expect(row.remaining == .unused)
    #expect(row.resetText == nil)
}

@Test func onlyGeminiPercentRowsCanShowInMenuBar() {
    let result = groups("""
        "gemini-5h":\(entry(0.5)),"gemini-credits":{"remaining_amount":42,"reset_time":"\(future)"},"3p-5h":\(entry(0.5))
        """)
    #expect(menuBarCandidates(result).map(\.id) == ["gemini-5h"])
}

@Test func fileIgnoresUnknownFields() {
    let json = #"""
        {"updated_at":"2026-11-30T00:00:00Z","source":"usage","plan_tier":"Google AI Ultra",
         "quota":{"gemini-5h":{"remaining_fraction":0.5,"reset_time":"\#(future)","reset_in_seconds":86400}}}
        """#
    let file = parseQuotaFile(Data(json.utf8))!
    #expect(file.updatedAt == "2026-11-30T00:00:00Z")
    #expect(file.quota.keys.sorted() == ["gemini-5h"])
    #expect(parseQuotaFile(Data(#"{"quota":{}}"#.utf8))?.updatedAt == nil)
}

private let updatedAgoCases: [(seconds: Int, expected: String)] = [
    (-30, "刚刚更新"),
    (59, "刚刚更新"),
    (60, "1分钟前更新"),
    (59 * 60 + 59, "59分钟前更新"),
    (3600, "1小时前更新"),
    (23 * 3600 + 59 * 60, "23小时前更新"),
    (86400, "1天前更新"),
    (3 * 86400 + 5 * 3600, "3天前更新"),
]

@Test(arguments: updatedAgoCases)
func updatedAgo(seconds: Int, expected: String) {
    #expect(updatedAgoText(from: now.addingTimeInterval(TimeInterval(-seconds)), now: now) == expected)
}

// MARK: - agy 输出

private func usageOutput(status: String = "SUCCESS", groups: String) -> Data {
    Data(#"{"status":"\#(status)","command":{"name":"usage","data":{"groups":[\#(groups)]}}}"#.utf8)
}

private let standardUsageGroups = """
    {"name":"Gemini Models","buckets":[
      {"id":"gemini-weekly","name":"Weekly","window":"7d","remaining_fraction":0.8231,"reset_time":"2026-12-06T10:09:04Z"},
      {"id":"gemini-5h","remaining_fraction":0.5310498476028442,"reset_time":"2026-12-01T06:21:08Z"}]},
    {"name":"Claude and GPT models","buckets":[
      {"id":"3p-weekly","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"},
      {"id":"3p-5h","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"}]}
    """

@Test func usageOutputCollectsBucketsFromAllGroups() {
    let quota = parseUsageOutput(usageOutput(groups: standardUsageGroups))
    #expect(quota?.keys.sorted() == ["3p-5h", "3p-weekly", "gemini-5h", "gemini-weekly"])
    #expect(quota?["gemini-weekly"]?.remainingFraction == 0.8231)
    #expect(quota?["gemini-weekly"]?.resetTime == "2026-12-06T10:09:04Z")
}

@Test func usageOutputKeepsAmountAndDisabledBuckets() {
    let quota = parseUsageOutput(usageOutput(groups: """
        {"name":"Other","buckets":[
          {"id":"gemini-credits","remaining_amount":42,"reset_time":"\(future)"},
          {"id":"gemini-off","remaining_fraction":0.1,"reset_time":"\(future)","disabled":true},
          {"id":"gemini-open"}]}
        """))
    #expect(quota?["gemini-credits"]?.remainingAmount == 42)
    #expect(quota?["gemini-credits"]?.remainingFraction == nil)
    #expect(quota?["gemini-off"]?.disabled == true)
    #expect(quota?["gemini-open"]?.resetTime == nil)
    // 带 disabled 的桶保留在数据里，由 buildGroups 隐藏。
    #expect(buildGroups(quota!, now: now)[0].rows.map(\.id) == ["gemini-credits", "gemini-open"])
}

@Test func usageOutputWithoutBucketsIsEmpty() {
    #expect(parseUsageOutput(usageOutput(groups: ""))?.isEmpty == true)
}

private let invalidUsageOutputs: [String] = [
    #"{"status":"ERROR","command":{"data":{"groups":[]}}}"#,
    #"{"status":"SUCCESS"}"#,
    #"{"status":"SUCCESS","command":{"name":"usage"}}"#,
    #"{"status":"SUCCESS","command":{"data":{"description":"x"}}}"#,
    #"{"command":{"data":{"groups":[]}}}"#,
    #"{"status":"SUCCESS","command":{"data":{"groups":[{"buckets":[{"remaining_fraction":1}]}]}}}"#,
    "not json",
    "",
]

@Test(arguments: invalidUsageOutputs)
func usageOutputRejectsInvalidInput(json: String) {
    #expect(parseUsageOutput(Data(json.utf8)) == nil)
}

@Test func usageOutputWithNonSuccessStatusIsRejected() {
    #expect(parseUsageOutput(usageOutput(status: "FAILURE", groups: standardUsageGroups)) == nil)
}

@Test func quotaFileRoundTrips() throws {
    let quota = try #require(parseUsageOutput(usageOutput(groups: standardUsageGroups)))
    let data = try #require(encodeQuotaFile(quota: quota, updatedAt: now))
    let file = try #require(parseQuotaFile(data))
    #expect(file.updatedAt == "2026-11-30T00:00:00Z")
    #expect(file.quota.keys.sorted() == quota.keys.sorted())
    #expect(file.quota["gemini-5h"]?.remainingFraction == quota["gemini-5h"]?.remainingFraction)
    #expect(file.quota["3p-5h"]?.resetTime == "1970-01-01T00:00:00Z")
}

@Test func quotaFileOmitsAbsentFields() throws {
    let entry = QuotaEntry(remainingAmount: 42, resetTime: future)
    let data = try #require(encodeQuotaFile(quota: ["gemini-credits": entry], updatedAt: now))
    #expect(String(decoding: data, as: UTF8.self) == #"{"quota":{"gemini-credits":{"remaining_amount":42,"reset_time":"2026-12-01T00:00:00Z"}},"updated_at":"2026-11-30T00:00:00Z"}"#)
}

// MARK: - 查找 agy

private let home = URL(filePath: "/Users/test")

private func findAgy(existing: [String], path: String = "/usr/bin:/custom/bin") -> String? {
    AgyCLI.findBinary(home: home, path: path, isExecutable: existing.contains)?.path
}

@Test func agyPrefersHomebrew() {
    let all = ["/custom/bin/agy", "/Users/test/.local/bin/agy", "/usr/local/bin/agy", "/opt/homebrew/bin/agy"]
    #expect(findAgy(existing: all) == "/opt/homebrew/bin/agy")
}

@Test func agyFallsBackThroughCandidates() {
    #expect(findAgy(existing: ["/custom/bin/agy", "/Users/test/.local/bin/agy", "/usr/local/bin/agy"]) == "/usr/local/bin/agy")
    #expect(findAgy(existing: ["/custom/bin/agy", "/Users/test/.local/bin/agy"]) == "/Users/test/.local/bin/agy")
    #expect(findAgy(existing: ["/custom/bin/agy"]) == "/custom/bin/agy")
}

@Test func agyMissingReturnsNil() {
    #expect(findAgy(existing: []) == nil)
    #expect(findAgy(existing: [], path: "") == nil)
}

@Test func agyErrorMessagesAreShort() {
    #expect(AgyCLIError.binaryNotFound.message == "未找到 agy 命令")
    #expect(AgyCLIError.failed.message == "无法获取额度")
}

// MARK: - 刷新间隔

@Test(arguments: [(5, 300.0), (15, 900.0), (60, 3600.0), (0, 300.0), (1, 300.0), (-5, 300.0)])
func refreshIntervalFallsBackToDefault(minutes: Int, seconds: Double) {
    #expect(RefreshInterval.seconds(minutes: minutes) == seconds)
}

// MARK: - 显示位置

@Test func presenceKeepsAtLeastOnePlace() {
    #expect(DisplayPresence.normalized(menuBar: true, dock: true) == DisplayPresence(menuBar: true, dock: true))
    #expect(DisplayPresence.normalized(menuBar: true, dock: false) == DisplayPresence(menuBar: true, dock: false))
    #expect(DisplayPresence.normalized(menuBar: false, dock: true) == DisplayPresence(menuBar: false, dock: true))
    #expect(DisplayPresence.normalized(menuBar: false, dock: false) == DisplayPresence(menuBar: true, dock: false))
}

// MARK: - Dock 图标

private let dockData = """
    "gemini-5h":\(entry(0.98)),"gemini-weekly":\(entry(0.9742038)),"3p-5h":\(entry(0.64)),"3p-weekly":\(entry(0.3))
    """

@Test func dockShowsSelectedBucketWithOtherGeminiWindow() {
    let model = makeDockIconModel(groups: groups(dockData), selectedID: "gemini-5h", showThirdParty: false)
    #expect(model == DockIconModel(windowTag: "5 Hour", percent: 98, companions: [DockCompanionBar(source: .gemini, percent: 97)]))
}

@Test func dockFollowsSelectedWeeklyBucket() {
    let model = makeDockIconModel(groups: groups(dockData), selectedID: "gemini-weekly", showThirdParty: false)
    #expect(model == DockIconModel(windowTag: "Week", percent: 97, companions: [DockCompanionBar(source: .gemini, percent: 98)]))
}

@Test func dockAddsLowestThirdPartyWhenEnabled() {
    let model = makeDockIconModel(groups: groups(dockData), selectedID: "gemini-5h", showThirdParty: true)
    #expect(model?.companions == [DockCompanionBar(source: .gemini, percent: 97), DockCompanionBar(source: .thirdParty, percent: 30)])
}

@Test func dockWithoutOtherGeminiWindowShowsOnlyThirdParty() {
    let model = makeDockIconModel(groups: groups(#""gemini-5h":\#(entry(0.5)),"3p-5h":\#(entry(0.4))"#), selectedID: "gemini-5h", showThirdParty: true)
    #expect(model?.companions == [DockCompanionBar(source: .thirdParty, percent: 40)])
}

@Test func dockWithoutGeminiPercentIsEmpty() {
    #expect(makeDockIconModel(groups: [], selectedID: MenuBarBucket.defaultID, showThirdParty: true) == nil)
    let amountOnly = groups(#""gemini-credits":{"remaining_amount":42,"reset_time":"\#(future)"},"3p-5h":\#(entry(0.5))"#)
    #expect(makeDockIconModel(groups: amountOnly, selectedID: "gemini-credits", showThirdParty: true) == nil)
}

@Test func dockShowsUnusedBucketAsFullAndSkipsAmountRows() {
    let result = groups("""
        "gemini-5h":\(entry(0.3, reset: "1970-01-01T00:00:00Z")),"gemini-credits":{"remaining_amount":42,"reset_time":"\(future)"}
        """)
    let model = makeDockIconModel(groups: result, selectedID: "gemini-5h", showThirdParty: false)
    #expect(model == DockIconModel(windowTag: "5 Hour", percent: 100, companions: []))
}

private let toneCases: [(percent: Int, tone: DockTone)] = [
    (0, .critical), (10, .critical), (11, .warning), (20, .warning), (21, .healthy), (100, .healthy),
]

@Test(arguments: toneCases)
func dockToneByPercent(percent: Int, tone: DockTone) {
    #expect(DockTone(percent: percent) == tone)
    #expect(DockIconModel(windowTag: "5 Hour", percent: percent, companions: []).tone == tone)
}

@Test(arguments: [("gemini-5h", "5 Hour"), ("gemini-weekly", "Week"), ("gemini-daily", "Day"), ("gemini-monthly", "Month"), ("gemini-pro", "PRO")])
func dockWindowTagIsShortLabel(id: String, tag: String) {
    #expect(dockWindowTag(id) == tag)
}

private let fillCases: [(percent: Int, width: Double)] = [(0, 0), (1, 6), (5, 6), (50, 39.5), (100, 79), (120, 79)]

@Test(arguments: fillCases)
func dockBarFillsAtLeastOneDotAboveZero(percent: Int, width: Double) {
    #expect(barFillWidth(percent: percent, totalWidth: 79, height: 6) == width)
}
