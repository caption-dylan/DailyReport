#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname) == Darwin ]] || { echo '需要 macOS 26 和 Xcode 26'; exit 1; }
mkdir -p Dist
swift build -c release --scratch-path Dist/build
BIN=$(swift build -c release --scratch-path Dist/build --show-bin-path)/DailyReport
APP="$PWD/Dist/DailyReport.app"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/DailyReport"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>DailyReport</string>
<key>CFBundleIdentifier</key><string>com.caption.dylan.DailyReport</string>
<key>CFBundleName</key><string>DailyReport</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
if [[ ${1:-} == --dmg ]]; then
  hdiutil create -volname DailyReport -srcfolder "$APP" -ov -format UDZO Dist/DailyReport.dmg
fi
echo "$APP"
