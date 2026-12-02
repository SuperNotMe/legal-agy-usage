<div align="center">

<img src="docs/icon.png" alt="Agy Usage 图标" width="128" height="128" />

# Agy Usage

**在 macOS 菜单栏与 Dock 实时显示 Antigravity CLI（`agy`）剩余额度的原生应用。**

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111?style=flat-square&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white)
![Zero Dependencies](https://img.shields.io/badge/dependencies-0-2563EB?style=flat-square)

[English](README.md) · 简体中文

</div>

Agy Usage 是一款零第三方依赖的原生 macOS Swift 应用，可在菜单栏和实时 Dock 图标中展示 Antigravity CLI（`agy`）的剩余额度。应用严格留在官方 CLI 边界内，仅调用本机 `agy -p "/usage"` 获取数据，不依赖钩子和 `jq`，也不触碰任何登录凭据。

> [!NOTE]
> **为什么叫 `legal-agy-usage`？**
> 应用本身不读取登录 Token、Keychain 钥匙串、浏览器 Cookie 或内部数据库，也不直接发起任何网络请求。全部额度数据均来自你本机已登录的官方 `agy` 命令。磁盘上唯一写入的文件是本地快照缓存 `~/Library/Application Support/agy-usage/quota.json`，用于下次启动时立即显示。

## 核心特性

### 菜单栏

- **紧凑状态项**：左侧显示单色 Gemini 图标，右侧显示向下取整的整数百分比（无数据时显示 `—`）。
- **可切换主额度**：默认显示 `gemini-5h`，可在面板中切换为任意带百分比的 Gemini 额度窗口；选中项缺失时自动回退到剩余最低的 Gemini 额度。
- **一键展开**：左键点击切换显示或关闭额度面板。

### 实时 Dock 图标

- **3D 玻璃底座**：由 CoreGraphics 实时绘制的圆角银灰底座，依次呈现彩色 Gemini 图标、短窗口标签（`5 Hour`、`Day`、`Week`、`Month`）和大号等宽百分比。
- **14 格分段主进度条**：未点亮格呈凹槽、点亮格带高光，并按剩余比例分三档变色：
  - `> 20%` — 黑色
  - `11%–20%` — 琥珀色（`#E58506`）
  - `0%–10%` — 红色（`#DC2626`）
- **副进度条**：主条下方最多展示 2 条细进度条——其余 Gemini 窗口的最低剩余比例，以及开启第三方额度后的 `Claude / GPT`（`3p`）最低剩余比例。
- **右键菜单**：支持打开/隐藏额度面板、立即刷新、切换菜单栏/Dock 显示位置、开关 `Claude / GPT` 和设置刷新间隔。

### 浮层额度面板

- **浅色玻璃外观**：`320 pt` 无边框悬浮 `NSPanel`，在 macOS 26+ 使用原生 Liquid Glass（`.glassEffect`），旧版系统回退 `.regularMaterial`，搭配果冻弹簧展开与柔和收起动效。
- **清晰分组卡片**：展示 `Gemini` 与可选的 `Claude / GPT` 卡片，提供保留两位小数的剩余百分比、细线进度条和重置倒计时。
- **设为主要显示项**：点击任意 Gemini 百分比行右侧的眼睛按钮，即可将其固定为菜单栏与 Dock 的主显示项。
- **浮层设置下拉栏**：点击底栏右侧 `...` 在卡片区上方展开设置菜单，切换显示位置、第三方额度与刷新间隔（`5`、`15`、`30`、`60` 分钟），不改变面板尺寸。

### 快捷键

| 快捷键 | 操作 |
| --- | --- |
| `⌘R` | 立即刷新额度 |
| `⌘Q` | 退出 Agy Usage |
| `Esc` | 关闭额度面板 |

## 快速开始

### 环境要求

- **运行环境**：macOS 14.0 及以上。
- **编译工具链**：安装含 Swift 6.0 的 Xcode Command Line Tools 即可，无需完整 Xcode。因面板代码使用了 `#available(macOS 26, *)` 与 `.glassEffect`，从源码编译需要包含 macOS 26 SDK 的工具链。
- **前置依赖**：本机已安装并登录 Antigravity CLI（`agy`）。应用依次在 `/opt/homebrew/bin`、`/usr/local/bin`、`~/.local/bin` 和 `PATH` 中查找可执行文件。

### 构建

```sh
scripts/build-app.sh
```

脚本会编译 Release 可执行文件，使用与实时 Dock 图标相同的 CoreGraphics 渲染代码自导出 `AppIcon.icns`，打包生成 `build/AgyUsage.app` 并执行本机 ad-hoc 签名（`codesign --force --sign -`），无需 Apple 开发者证书。

### 安装并运行

```sh
cp -R build/AgyUsage.app /Applications/
open /Applications/AgyUsage.app
```

## 配置说明

可在面板底栏的 `...` 下拉栏或 Dock 图标右键菜单中修改配置。**菜单栏**与**Dock** 至少保留一处开启。

| 界面设置 | `UserDefaults` 键 | 默认值 | 可选值与说明 |
| --- | --- | --- | --- |
| 在菜单栏显示 | `showInMenuBar` | `true` | Dock 显示关闭时，界面禁用此开关 |
| 在 Dock 显示 | `showInDock` | `true` | 菜单栏显示关闭时，界面禁用此开关 |
| 显示 Claude / GPT | `showThirdParty` | `false` | 控制面板分组及 Dock 第二条副进度条 |
| 刷新间隔 | `refreshIntervalMinutes` | `5` | `5`、`15`、`30` 或 `60` 分钟（越界值回退为 `5`） |
| 设为主要显示项 | `menuBarBucket` | `"gemini-5h"` | 任意 Gemini 百分比额度 ID |

> [!TIP]
> 以上 5 个键均通过 KVO 实时监听，使用 `defaults write io.github.supernotme.agy-usage <键> <值>` 修改后会即时生效，无需重启应用。若外部同时将 `showInMenuBar` 与 `showInDock` 设为 `false`，应用会自动恢复 `showInMenuBar = true`。

## 工作原理

1. **调用 CLI**：以空标准输入运行 `agy -p /usage --output-format json --print-timeout 20s`，内置 25 秒看门狗超时与单实例并发控制，同时注入 `AGY_USAGE_REFRESHING=1` 供用户自定义钩子跳过递归调用。
2. **解析数据**：读取 `command.data.groups[].buckets`，过滤 `disabled` 条目，按 ID 前缀分组（`gemini` → `Gemini`，`3p` → `Claude / GPT`）；`reset_time` 缺失或已过期的条目视为未使用（`100%`）。
3. **双时钟与唤醒刷新**：拉取时钟按设定间隔运行 `agy`，显示时钟每 60 秒更新一次倒计时与相对更新时间；Mac 睡眠唤醒后若缓存已过期则立即刷新。
4. **容错与日志**：已有缓存时若本次刷新失败，界面继续保留上次数据，并在底栏状态胶囊拼接错误与更新时间；详细诊断日志写入 macOS 统一日志（`subsystem: io.github.supernotme.agy-usage`，`category: AgyCLI`）。

## 开发与测试

### 运行测试

```sh
swift test
```

单元测试基于 Swift Testing（`Tests/AgyUsageTests/QuotaTests.swift`），覆盖额度 JSON 解析、分组排序、百分比截断、倒计时文案、缓存读写、`agy` 路径查找、刷新间隔校验、显示位置约束以及 Dock 分段计算。

### 导出应用图标

```sh
swift run AgyUsage --render-app-icon /tmp/AppIcon.iconset
```

直接调用 `DockIconRenderer` 导出 `iconutil` 所需的 10 张 PNG（`16`–`512 pt` 的 `1x` 与 `2x`）。
