# Agy Usage

在 macOS 菜单栏显示 Antigravity CLI（`agy`）的剩余额度。应用只读本地文件 `~/Library/Application Support/agy-usage/quota.json`，不启动 `agy`，不访问网络。

## 1. 安装 statusline 脚本

```sh
install -m 755 scripts/statusline.sh ~/.gemini/antigravity-cli/statusline.sh
```

在 `~/.gemini/antigravity-cli/settings.json` 中加入：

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
