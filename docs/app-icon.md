# DailyReport macOS 图标

图标原始素材位于 `app_icons/`，不要将预览图作为应用图标，也不要给满画布源图额外添加圆角或白色底板。

| 源文件 | 用途 |
| --- | --- |
| layer_background_1024.png | 新系统的满画布背景层 |
| layer_foreground_1024.png | 新系统的透明日历前景层 |
| fullbleed_1024.png | 满画布合成参考图 |
| legacy_1024.png | 旧版透明圆角 ICNS 源图 |
| preview.png | 仅用于设计预览 |
| icon.json | Icon Composer 图层描述 |

在 macOS 上使用完整 Xcode 26 或更新版本：

```bash
bash scripts/build_icon.sh
bash scripts/package.sh
# 或生成 DMG
bash scripts/package.sh --dmg
```

新版通过 actool 生成 Assets.car，Info.plist 使用 CFBundleIconName；旧版通过 iconutil 生成 10 个标准尺寸的 AppIcon.icns，Info.plist 使用 CFBundleIconFile。所有生成资源和临时文件位于 Dist；资源必须先生成，再签名。源图不修改，旧版的透明光学安全边距不裁除，新版不使用预先裁圆角的旧版图。

检查打包结果：

```bash
ls -lh Dist/DailyReport.app/Contents/Resources/{Assets.car,AppIcon.icns}
/usr/libexec/PlistBuddy -c 'Print :CFBundleIconName' Dist/DailyReport.app/Contents/Info.plist
codesign --verify --strict Dist/DailyReport.app
```

图标资源提供新旧表示，不代表应用已经支持在 macOS 26 以下运行：应用当前的最低系统版本仍为 26.0。最终 Dock、Finder 和 DMG 中的圆角、尺寸以及新系统外观由真实 macOS 环境验证。Icon Composer 的 JSON 结构并非 Apple 公开的稳定 API，Xcode 更新后如有变更需重新检查 actool 输出。
