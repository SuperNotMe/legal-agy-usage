# Agy Usage

在 macOS 菜单栏和 Dock 显示 Antigravity CLI（`agy`）的剩余额度。Dock 图标实时显示主要额度；显示位置可在面板菜单或 Dock 图标的右键菜单中切换，至少保留一处。

应用定时运行本机的 `agy -p "/usage"` 获取额度，间隔在面板菜单中设置，也可以随时手动刷新。它不依赖钩子和 `jq`，不读取登录凭据，不访问网络。本地只缓存最近一次的结果（`~/Library/Application Support/agy-usage/quota.json`），用于下次启动时立即显示。

## 1. 构建

```sh
scripts/build-app.sh
```

产物是 `build/AgyUsage.app`。

## 2. 安装并打开

```sh
cp -R build/AgyUsage.app /Applications/
open /Applications/AgyUsage.app
```
