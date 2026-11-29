#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname) == Darwin ]] || { echo '需要 macOS 26 和 Xcode 26'; exit 1; }
mkdir -p Dist
# Build both icon representations before packaging and signing.
bash scripts/build_icon.sh "$PWD/Dist/icon-resources"
swift build -c release --scratch-path Dist/build
BIN=$(swift build -c release --scratch-path Dist/build --show-bin-path)/DailyReport
APP="$PWD/Dist/DailyReport.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$PWD/Dist/icon-resources/Assets.car" "$APP/Contents/Resources/Assets.car"
cp "$PWD/Dist/icon-resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$BIN" "$APP/Contents/MacOS/DailyReport"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>DailyReport</string>
<key>CFBundleIdentifier</key><string>com.caption.dylan.DailyReport</string>
<key>CFBundleName</key><string>DailyReport</string>
<key>CFBundleIconName</key><string>AppIcon</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
/usr/bin/plutil -lint "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
if [[ ${1:-} == --dmg ]]; then
  hdiutil create -volname DailyReport -srcfolder "$APP" -ov -format UDZO Dist/DailyReport.dmg
fi
echo "$APP"
