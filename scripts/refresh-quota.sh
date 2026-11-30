#!/bin/sh
# agy 的 SessionStart / Stop 钩子调用本脚本，用 `agy -p "/usage"` 刷新额度文件。
# T3 Code 等通过 ACP 运行的 agy 不调用 statusLine，只有钩子会触发，所以需要这条路径。
#
# 钩子同步执行，会阻塞 agy；查询约需 6 秒，所以本脚本立即输出 {} 返回，查询放到后台进程。

echo '{}' # 钩子必须输出 JSON；{} 表示不注入内容、不阻止停止。

# 防循环：后台查询本身也是一次 agy 运行，会再次触发钩子。查询时设置这个变量，再次进入时直接退出。
[ -n "${AGY_USAGE_REFRESHING:-}" ] && exit 0

dir="$HOME/Library/Application Support/agy-usage"
file="$dir/quota.json"
lock="$dir/refresh.lock"
tmp="$dir/quota.json.usage-tmp" # 与 statusline.sh 的临时文件分开，两者同时写时互不覆盖

# 节流：额度文件（statusLine 或本脚本写的）比最小间隔新时，不查询。间隔在菜单栏面板里设置。
interval=$(defaults read io.github.supernotme.agy-usage refreshIntervalMinutes 2>/dev/null)
case "$interval" in
  '' | *[!0-9]*) interval=5 ;;
esac
if [ -f "$file" ] && [ $(($(date +%s) - $(stat -f %m "$file"))) -lt $((interval * 60)) ]; then
  exit 0
fi

mkdir -p "$dir"
# 锁：同一时刻只跑一个查询（例如多个会话同时启动）。查询异常中断时锁目录会残留，超过 2 分钟视为失效。
find "$lock" -maxdepth 0 -mmin +2 -exec rmdir {} \; 2>/dev/null
mkdir "$lock" 2>/dev/null || exit 0

# 后台查询：关闭标准输入输出，agy 不必等它结束。
# 查询失败或输出不是 SUCCESS 时，jq -e 返回非 0，不覆盖现有文件。
(
  trap 'rm -f "$tmp"; rmdir "$lock"' EXIT
  cd "$HOME" || exit 1
  # 只保存额度字段（输出里有邮箱等其他信息，不保存）。格式与 statusline.sh 写的相同。
  AGY_USAGE_REFRESHING=1 /opt/homebrew/bin/agy -p "/usage" --output-format json \
    | /usr/bin/jq -ce 'select(.status == "SUCCESS") | {
        updated_at: (now | todate),
        source: "usage",
        quota: ([.command.data.groups[].buckets[] | {(.id): {remaining_fraction, reset_time}}] | add)
      }' > "$tmp" \
    && mv "$tmp" "$file"
) < /dev/null > /dev/null 2>&1 &
