#!/bin/sh
# agy 每次状态变化都调用本脚本，stdin 是会话状态 JSON。
# 只在会话启动（initializing）和每轮回复结束（idle）时写文件，其他状态直接退出。
# 只保存额度字段（JSON 里有邮箱，不保存），先写临时文件再改名，保证读的一方读到完整文件。
input=$(cat)
case "$(printf '%s' "$input" | /usr/bin/jq -r '.agent_state')" in
  initializing | idle) ;;
  *) exit 0 ;;
esac

dir="$HOME/Library/Application Support/agy-usage"
mkdir -p "$dir"
printf '%s' "$input" | /usr/bin/jq -c '{updated_at: (now | todate), source: "statusline", plan_tier, quota}' > "$dir/quota.json.tmp" \
  && mv "$dir/quota.json.tmp" "$dir/quota.json"
