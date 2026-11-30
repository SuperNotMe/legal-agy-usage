// 最小可运行检查：`pnpm check`（时区固定为 Asia/Shanghai，见 package.json）。
// 先用样例断言解析与显示值，再打印真实额度文件的菜单内容。
import assert from "node:assert/strict";
import { buildQuotaView, loadQuotaView, parseQuotaFile, QUOTA_FILE, type QuotaView } from "../src/quota.ts";

const SAMPLE = `{"updated_at":"2026-11-30T01:43:27Z","plan_tier":"Google AI Ultra","quota":{
 "3p-5h":{"remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z","reset_in_seconds":0},
 "3p-weekly":{"remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z","reset_in_seconds":0},
 "gemini-5h":{"remaining_fraction":0.98998666,"reset_time":"2026-11-30T06:29:23Z","reset_in_seconds":17155},
 "gemini-weekly":{"remaining_fraction":0.9742038,"reset_time":"2026-12-06T10:09:04Z","reset_in_seconds":548736}}}`;

function print(label: string, view: QuotaView) {
  console.log(`\n== ${label}`);
  console.log(`菜单栏标题：${view.title}`);
  if (view.groups.length === 0) console.log("（无分组）");
  for (const group of view.groups) {
    console.log(`[${group.title}]`);
    for (const row of group.rows) console.log(`  ${row.title}${row.subtitle ? `  |  ${row.subtitle}` : ""}`);
  }
}

function rows(view: QuotaView) {
  return view.groups.map((group) => ({ group: group.title, rows: group.rows.map((row) => [row.title, row.subtitle]) }));
}

const sampleQuota = parseQuotaFile(SAMPLE);

// 样例，重置时间之前：Gemini 两项显示百分比，Claude / GPT 两项未使用。
const before = buildQuotaView(sampleQuota, new Date("2026-11-30T02:00:00Z"));
print("样例（重置前）", before);
assert.equal(before.title, "97%");
assert.deepEqual(rows(before), [
  {
    group: "Gemini",
    rows: [
      ["5 小时  98%", "11月30日 14:29 重置"],
      ["周额度  97%", "12月6日 18:09 重置"],
    ],
  },
  {
    group: "Claude / GPT",
    rows: [
      ["5 小时  未使用", undefined],
      ["周额度  未使用", undefined],
    ],
  },
]);

// 样例，所有重置时间都已过：全部显示未使用，标题按 100% 计。
const after = buildQuotaView(sampleQuota, new Date("2026-12-07T00:00:00Z"));
print("样例（重置后）", after);
assert.equal(after.title, "100%");
assert.ok(after.groups.every((group) => group.rows.every((row) => row.title.endsWith("未使用") && !row.subtitle)));

// disabled、remaining_amount、未知前缀。
const mixed = buildQuotaView(
  {
    "gemini-weekly": { remaining_fraction: 0.5, reset_time: "2026-12-06T10:09:04Z", disabled: true },
    "gemini-5h": { remaining_amount: 1200, reset_time: "2026-11-30T06:29:23Z" },
    "foo-weekly": { remaining_fraction: 0.25, reset_time: "2026-12-06T10:09:04Z" },
    "3p-monthly": { remaining_fraction: 0.5, reset_time: "2026-12-06T10:09:04Z" },
  },
  new Date("2026-11-30T02:00:00Z"),
);
print("disabled / remaining_amount / 未知前缀", mixed);
assert.equal(mixed.title, "—");
assert.deepEqual(
  mixed.groups.map((group) => group.title),
  ["Gemini", "Claude / GPT", "foo"],
);
assert.equal(mixed.groups[0].rows[0].title, "5 小时  1200");
assert.equal(mixed.groups[1].rows[0].title, "3p-monthly  50%");

// 浮点误差：0.57 * 100 = 56.99999999999999，必须显示 57%。
const float = buildQuotaView(
  { "gemini-weekly": { remaining_fraction: 0.57, reset_time: "2026-12-06T10:09:04Z" } },
  new Date("2026-11-30T02:00:00Z"),
);
assert.equal(float.title, "57%");

// 无法解析：没有分组，标题为 —。
for (const broken of ["", "not json", "null", '{"updated_at":"x"}']) {
  const view = buildQuotaView(parseQuotaFile(broken), new Date());
  assert.deepEqual(view, { title: "—", groups: [] });
}
console.log("\n样例断言全部通过");

// 真实文件，使用当前时间与本机时区。
print(`真实文件 ${QUOTA_FILE}`, loadQuotaView());
