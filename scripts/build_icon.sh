#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="$ROOT/app_icons"
OUTPUT="${1:-$ROOT/Dist/icon-resources}"
[[ "$(uname)" == Darwin ]] || { echo "图标编译需要 macOS 和 Xcode 26+" >&2; exit 1; }
mkdir -p "$ROOT/Dist" "$OUTPUT"
WORK="$(mktemp -d "$ROOT/Dist/.icons.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
for name in legacy_1024.png layer_background_1024.png layer_foreground_1024.png fullbleed_1024.png; do
  file="$SOURCE/$name"
  [[ -f "$file" ]] || { echo "缺少图标源文件：$file" >&2; exit 1; }
  size="$(/usr/bin/sips -g pixelWidth -g pixelHeight "$file")"
  [[ "$(printf '%s\n' "$size" | awk '/pixelWidth:/{print $2}')" == 1024 && "$(printf '%s\n' "$size" | awk '/pixelHeight:/{print $2}')" == 1024 ]] || { echo "图标必须是 1024×1024：$name" >&2; exit 1; }
done
ICON="$WORK/AppIcon.icon"
ICONSET="$WORK/AppIcon.iconset"
COMPILED="$WORK/compiled"
mkdir -p "$ICON/Assets" "$ICONSET" "$COMPILED"
cp "$SOURCE/layer_background_1024.png" "$ICON/Assets/Background.png"
cp "$SOURCE/layer_foreground_1024.png" "$ICON/Assets/Foreground.png"
cp "$SOURCE/icon.json" "$ICON/icon.json"

# Modern macOS: use the native layered icon, not a pre-rounded image.
xcrun actool "$ICON" --compile "$COMPILED" --platform macosx \
  --target-device mac --minimum-deployment-target 26.0 --app-icon AppIcon \
  --output-partial-info-plist "$WORK/icon-info.plist" --warnings --errors
[[ -s "$COMPILED/Assets.car" ]] || { echo "未生成 Assets.car，检查 Xcode 26+ 环境" >&2; exit 1; }

# Legacy fallback: retain the authored transparent continuous corners and optical inset.
# Do not add another margin, background, corner mask or crop.
for size in 16 32 128 256 512; do
  /usr/bin/sips -s format png -z "$size" "$size" "$SOURCE/legacy_1024.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  pixels=$((size * 2))
  /usr/bin/sips -s format png -z "$pixels" "$pixels" "$SOURCE/legacy_1024.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
/usr/bin/iconutil -c icns "$ICONSET" -o "$WORK/AppIcon.icns"
[[ -s "$WORK/AppIcon.icns" ]] || { echo "未生成 AppIcon.icns" >&2; exit 1; }
cp "$COMPILED/Assets.car" "$OUTPUT/Assets.car"
cp "$WORK/AppIcon.icns" "$OUTPUT/AppIcon.icns"
echo "已生成新版 Assets.car 与旧版 AppIcon.icns：$OUTPUT"
