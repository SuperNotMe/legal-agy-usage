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
    #expect(groups(#""gemini-5h":\#(entry(0.57))"#)[0].rows[0].remaining == .percent(57))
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
    #expect(menuBarText(result) == "80%")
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

@Test func menuBarShowsLowestGeminiPercent() {
    let result = groups("""
        "gemini-5h":\(entry(0.98)),"gemini-weekly":\(entry(0.9742038)),"3p-5h":\(entry(0.1))
        """)
    #expect(menuBarText(result) == "97%")
    #expect(menuBarText(groups(#""gemini-5h":\#(entry(0.3, reset: "1970-01-01T00:00:00Z"))"#)) == "100%")
    #expect(menuBarText([]) == "—")
    #expect(parseQuotaFile(Data("not json".utf8)) == nil)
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
