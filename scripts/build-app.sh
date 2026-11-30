#!/bin/sh
# 构建 build/AgyUsage.app，并做 ad-hoc 签名（本机使用，无需开发者证书）。
set -eu
cd "$(dirname "$0")/.."

swift build -c release
binary="$(swift build -c release --show-bin-path)/AgyUsage"

app=build/AgyUsage.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$binary" "$app/Contents/MacOS/AgyUsage"

# LSUIElement：只在菜单栏显示，不出现在 Dock。LSMinimumSystemVersion 与 Package.swift 一致。
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>io.github.supernotme.agy-usage</string>
  <key>CFBundleName</key><string>Agy Usage</string>
  <key>CFBundleDisplayName</key><string>Agy Usage</string>
  <key>CFBundleExecutable</key><string>AgyUsage</string>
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
