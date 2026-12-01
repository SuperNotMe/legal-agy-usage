# Agy Usage

在 macOS 菜单栏和 Dock 显示 Antigravity CLI（`agy`）的剩余额度。Dock 图标实时显示主要额度；显示位置可在面板菜单或 Dock 图标的右键菜单中切换，至少保留一处。应用只读本地文件 `~/Library/Application Support/agy-usage/quota.json`，不启动 `agy`，不访问网络。文件由 agy 的钩子和 statusLine 写入。

## 1. 安装脚本和钩子

```sh
scripts/install-hooks.sh
```

脚本做以下两件事：

- 安装 `statusline.sh` 和 `refresh-quota.sh` 到 `~/.gemini/antigravity-cli/`。
- 在 `~/.gemini/config/hooks.json` 中登记 `agy-usage` 钩子组。会话开始和每轮回复结束时，钩子在后台运行 `agy -p "/usage"` 刷新额度。两次刷新的最小间隔在面板菜单中设置。

终端里的 `agy` 还可以用 statusLine 刷新额度。在 `~/.gemini/antigravity-cli/settings.json` 中加入：

```json
"statusLine": {
  "type": "command",
  "command": "~/.gemini/antigravity-cli/statusline.sh",
  "enabled": true,
  "stack_with_default": true
}
```

启动一次 `agy`，额度文件随即生成。

## 2. 构建

```sh
scripts/build-app.sh
```

产物是 `build/AgyUsage.app`。

## 3. 安装并打开

```sh
cp -R build/AgyUsage.app /Applications/
open /Applications/AgyUsage.app
```
