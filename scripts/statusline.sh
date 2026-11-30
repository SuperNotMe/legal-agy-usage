#!/bin/sh
# agy 每次状态变化都调用本脚本，stdin 是会话状态 JSON。
# 只保存额度字段（JSON 里有邮箱，不保存），先写临时文件再改名，保证读的一方读到完整文件。
dir="$HOME/Library/Application Support/agy-usage"
mkdir -p "$dir"
/usr/bin/jq -c '{updated_at: (now | todate), plan_tier, quota}' > "$dir/quota.json.tmp" \
  && mv "$dir/quota.json.tmp" "$dir/quota.json"
