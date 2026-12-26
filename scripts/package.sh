#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
[[ $(uname) == Darwin ]] || { echo '需要 macOS 26 和 Xcode 26' >&2; exit 1; }

SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-AC_NOTARY}"
CREATE_DMG=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --unsigned) SIGNING_IDENTITY=-; shift ;;
        --identity)
            [[ $# -ge 2 ]] || { echo '缺少 --identity 参数' >&2; exit 2; }
            SIGNING_IDENTITY="$2"; shift 2 ;;
        --notary-profile)
            [[ $# -ge 2 ]] || { echo '缺少 --notary-profile 参数' >&2; exit 2; }
            NOTARY_PROFILE="$2"; shift 2 ;;
        --dmg) CREATE_DMG=1; shift ;;
        --help|-h)
            cat <<'HELP'
用法: bash scripts/package.sh [选项]

默认执行 Developer ID 签名、Apple 公证并 Staple 到 App。
选项:
  --dmg                    额外生成经过签名、公证和 Staple 的 DMG
  --identity HASH          指定 Developer ID Application 证书 SHA-1
  --notary-profile NAME    指定 notarytool 钥匙串配置（默认 AC_NOTARY）
  --unsigned               仅生成 ad-hoc 签名的本地测试包，不公证
HELP
            exit 0 ;;
        *) echo "未知参数: $1" >&2; exit 2 ;;
    esac
done

for command_name in swift codesign security xcrun ditto; do
    command -v "$command_name" >/dev/null 2>&1 || {
        echo "构建环境缺少 $command_name" >&2
        exit 1
    }
done
if [[ "$CREATE_DMG" == 1 ]]; then
    command -v hdiutil >/dev/null 2>&1 || { echo '构建环境缺少 hdiutil' >&2; exit 1; }
fi

if [[ "$SIGNING_IDENTITY" != "-" ]]; then
    if [[ -z "$SIGNING_IDENTITY" ]]; then
        identities="$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/ {print $2}')"
        [[ -n "$identities" && "$identities" != *$'\n'* ]] || {
            echo '未找到唯一 Developer ID Application 证书，请使用 --identity 指定证书 SHA-1。' >&2
            exit 1
        }
        SIGNING_IDENTITY="$identities"
    fi
    security find-identity -v -p codesigning |
        grep -F -- "$SIGNING_IDENTITY" |
        grep 'Developer ID Application:' >/dev/null || {
            echo "无效的 Developer ID Application 证书: $SIGNING_IDENTITY" >&2
            exit 1
        }
    xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null || {
        echo "无法使用公证配置 '$NOTARY_PROFILE'，请先运行 xcrun notarytool store-credentials。" >&2
        exit 1
    }
fi

mkdir -p Dist
bash scripts/build_icon.sh "$PWD/Dist/icon-resources"
swift build -c release --scratch-path Dist/build
BIN="$(swift build -c release --scratch-path Dist/build --show-bin-path)/DailyReport"
APP="$PWD/Dist/DailyReport.app"
[[ -x "$BIN" ]] || { echo "找不到构建产物: $BIN" >&2; exit 1; }

rm -rf "$APP"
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

if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    echo '[签名] 使用 ad-hoc 签名（仅本地测试，不支持公证）'
    codesign --force --sign - "$APP"
else
    echo '[签名] 使用 Developer ID Application + Hardened Runtime'
    codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$APP"
fi
codesign --verify --deep --strict --verbose=2 "$APP"

if [[ "$SIGNING_IDENTITY" != "-" ]]; then
    WORK_DIR="$(mktemp -d "$PWD/Dist/.notary.XXXXXXXX")"
    trap 'rm -rf "$WORK_DIR"' EXIT
    echo '[公证] 提交 App 并等待 Apple 完成公证'
    ditto -c -k --sequesterRsrc --keepParent "$APP" "$WORK_DIR/DailyReport-notary.zip"
    xcrun notarytool submit "$WORK_DIR/DailyReport-notary.zip" \
        --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$WORK_DIR/notary.json"
    cat "$WORK_DIR/notary.json"
    NOTARY_STATUS="$(/usr/bin/plutil -extract status raw -o - "$WORK_DIR/notary.json")"
    [[ "$NOTARY_STATUS" == Accepted ]] || {
        echo "Apple 公证未通过: $NOTARY_STATUS" >&2
        exit 1
    }
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"
    spctl --assess --type execute --verbose=2 "$APP"
fi

if [[ "$CREATE_DMG" == 1 ]]; then
    echo '[DMG] 生成分发镜像'
    WORK_DIR="${WORK_DIR:-$(mktemp -d "$PWD/Dist/.dmg.XXXXXXXX")}"
    if [[ -z "${NOTARY_WORK_DIR:-}" ]]; then
        trap 'rm -rf "$WORK_DIR"' EXIT
    fi
    mkdir -p "$WORK_DIR/dmg"
    ditto "$APP" "$WORK_DIR/dmg/DailyReport.app"
    ln -s /Applications "$WORK_DIR/dmg/Applications"
    DMG="$PWD/Dist/DailyReport.dmg"
    hdiutil create -volname DailyReport -srcfolder "$WORK_DIR/dmg" -ov -format UDZO "$DMG"
    if [[ "$SIGNING_IDENTITY" != "-" ]]; then
        codesign --force --timestamp --sign "$SIGNING_IDENTITY" "$DMG"
        xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$WORK_DIR/dmg-notary.json"
        cat "$WORK_DIR/dmg-notary.json"
        DMG_STATUS="$(/usr/bin/plutil -extract status raw -o - "$WORK_DIR/dmg-notary.json")"
        [[ "$DMG_STATUS" == Accepted ]] || { echo "DMG 公证未通过: $DMG_STATUS" >&2; exit 1; }
        xcrun stapler staple "$DMG"
        xcrun stapler validate "$DMG"
        spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
    fi
    hdiutil verify "$DMG"
    echo "DMG: $DMG"
fi

echo "打包完成: $APP"
if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    echo '签名模式: ad-hoc（未公证，仅本机测试）'
else
    echo "签名证书: $SIGNING_IDENTITY"
    echo "公证配置: $NOTARY_PROFILE"
    echo '签名、公证及 Staple 验证通过。'
fi
