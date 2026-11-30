import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

// agy 的 statusLine 钩子写入的额度文件。本模块只读这个文件，不启动 agy，不访问网络。
export const QUOTA_FILE = join(homedir(), "Library/Application Support/agy-usage/quota.json");

/** 文件里的一项额度。`remaining_fraction` 和 `remaining_amount` 二选一。 */
export interface RawQuotaEntry {
  remaining_fraction?: number;
  remaining_amount?: number;
  reset_time: string;
  disabled?: boolean;
}

export interface QuotaRow {
  id: string;
  title: string; // 例：周额度  97%
  subtitle?: string; // 例：12月6日 18:09 重置
  percent?: number; // 向下取整的剩余百分比；只有 remaining_amount 时没有
}

export interface QuotaGroup {
  prefix: string; // bucket ID 的第一段，例：gemini
  title: string;
  rows: QuotaRow[];
}

export interface QuotaView {
  title: string; // 菜单栏标题
  groups: QuotaGroup[];
}

// 已知分组，顺序即菜单顺序；未知前缀排在后面，组名用前缀原文。
const KNOWN_GROUPS = [
  { prefix: "gemini", title: "Gemini" },
  { prefix: "3p", title: "Claude / GPT" },
];

const NO_DATA_TITLE = "—";

const resetFormat = new Intl.DateTimeFormat("zh-CN", {
  month: "long",
  day: "numeric",
  hour: "2-digit",
  minute: "2-digit",
  hourCycle: "h23",
});

export function readQuotaFile(path = QUOTA_FILE): string | undefined {
  try {
    return readFileSync(path, "utf8");
  } catch {
    return undefined;
  }
}

/** 返回 `quota` 字段；内容无法解析时返回 undefined。 */
export function parseQuotaFile(text: string): Record<string, RawQuotaEntry> | undefined {
  try {
    const { quota } = JSON.parse(text);
    return typeof quota === "object" && quota !== null ? quota : undefined;
  } catch {
    return undefined;
  }
}

export function loadQuotaView(now = new Date()): QuotaView {
  const text = readQuotaFile();
  const quota = text === undefined ? undefined : parseQuotaFile(text);
  return buildQuotaView(quota, now);
}

export function buildQuotaView(quota: Record<string, RawQuotaEntry> | undefined, now: Date): QuotaView {
  const groups = quota === undefined ? [] : groupRows(quota, now);
  return { title: menuBarTitle(groups), groups };
}

function groupRows(quota: Record<string, RawQuotaEntry>, now: Date): QuotaGroup[] {
  const rowsByPrefix = new Map<string, QuotaRow[]>();
  for (const [id, entry] of Object.entries(quota)) {
    if (entry.disabled) continue;
    const prefix = id.split("-")[0];
    rowsByPrefix.set(prefix, [...(rowsByPrefix.get(prefix) ?? []), toRow(id, entry, now)]);
  }

  const knownPrefixes = KNOWN_GROUPS.map((group) => group.prefix);
  const unknownPrefixes = [...rowsByPrefix.keys()].filter((prefix) => !knownPrefixes.includes(prefix));
  return [...knownPrefixes, ...unknownPrefixes]
    .filter((prefix) => rowsByPrefix.has(prefix))
    .map((prefix) => ({
      prefix,
      title: KNOWN_GROUPS.find((group) => group.prefix === prefix)?.title ?? prefix,
      rows: rowsByPrefix.get(prefix) ?? [],
    }));
}

function toRow(id: string, entry: RawQuotaEntry, now: Date): QuotaRow {
  const window = windowLabel(id);

  // reset_time 为 1970-01-01 或已过期，都表示额度已重置、当前窗口尚未使用。
  const resetAt = Date.parse(entry.reset_time);
  if (!(resetAt > now.getTime())) {
    return { id, title: `${window}  未使用`, percent: 100 };
  }

  const percent = entry.remaining_fraction === undefined ? undefined : toPercent(entry.remaining_fraction);
  const value = percent === undefined ? String(entry.remaining_amount) : `${percent}%`;
  return { id, title: `${window}  ${value}`, subtitle: `${resetFormat.format(resetAt)} 重置`, percent };
}

// 向下取整前加一个极小的容差，避免浮点误差：0.57 * 100 = 56.99999999999999。
function toPercent(fraction: number): number {
  return Math.floor(fraction * 100 + 1e-9);
}

function windowLabel(id: string): string {
  if (id.endsWith("-weekly")) return "周额度";
  if (id.endsWith("-5h")) return "5 小时";
  return id;
}

/** 所有 gemini 额度里最低的剩余百分比；没有数据时显示 —。 */
function menuBarTitle(groups: QuotaGroup[]): string {
  const geminiRows = groups.find((group) => group.prefix === "gemini")?.rows ?? [];
  const percents = geminiRows.flatMap((row) => (row.percent === undefined ? [] : [row.percent]));
  return percents.length === 0 ? NO_DATA_TITLE : `${Math.min(...percents)}%`;
}
