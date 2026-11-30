#!/bin/sh
# 安装 statusline.sh 和 refresh-quota.sh，并在 agy 的 hooks.json 中登记 agy-usage 钩子组。
# 可以重复运行：每次覆盖脚本，并替换 agy-usage 组；hooks.json 中的其他组保持不变。
set -eu
cd "$(dirname "$0")"

install_dir="$HOME/.gemini/antigravity-cli"
hooks="$HOME/.gemini/config/hooks.json"
refresh="$install_dir/refresh-quota.sh"

install -m 755 statusline.sh refresh-quota.sh "$install_dir/"

mkdir -p "$(dirname "$hooks")"
[ -f "$hooks" ] || echo '{}' > "$hooks"
# hooks.json 可能是软链接（T3 Code 的配置目录链接到这里），写回原文件而不是替换链接。
merged=$(/usr/bin/jq --arg command "$refresh" '
  .["agy-usage"] = {
    SessionStart: [{type: "command", command: $command, timeout: 5}],
    Stop: [{type: "command", command: $command, timeout: 5}]
  }' "$hooks")
printf '%s\n' "$merged" > "$hooks"

echo "已安装 $install_dir/statusline.sh、$refresh，并更新 $hooks"
