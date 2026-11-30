# Agy Usage

在 Tinycast 菜单栏显示 Antigravity CLI（`agy`）的剩余额度。插件只读本地文件 `~/Library/Application Support/agy-usage/quota.json`，不启动 `agy`，不访问网络。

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
pnpm install
pnpm build
```

产物在 `build/`。

## 3. 导入 Tinycast

设置 → Extensions，打开 Enable extensions。在 Install 区的 Add from folder 点 Choose…，选择 `build/`。然后在 Installed 区的 Agy Usage 命令上打开 Show in menu bar。
