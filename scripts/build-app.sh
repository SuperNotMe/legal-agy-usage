#!/bin/sh
# 构建 build/AgyUsage.app，并做 ad-hoc 签名（本机使用，无需开发者证书）。
set -eu
cd "$(dirname "$0")/.."

swift build -c release
binary="$(swift build -c release --show-bin-path)/AgyUsage"

app=build/AgyUsage.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/AgyUsage"

# 应用图标与 Dock 实时图标用同一套绘制代码，由二进制自己导出。
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
iconset="$workdir/AppIcon.iconset"
"$binary" --render-app-icon "$iconset"
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"

# LSUIElement：启动时不出现在 Dock；应用按「在 Dock 显示」设置自己切换。LSMinimumSystemVersion 与 Package.swift 一致。
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>io.github.supernotme.agy-usage</string>
  <key>CFBundleName</key><string>Agy Usage</string>
  <key>CFBundleDisplayName</key><string>Agy Usage</string>
  <key>CFBundleExecutable</key><string>AgyUsage</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>0.1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$app"
echo "已生成 $app"
