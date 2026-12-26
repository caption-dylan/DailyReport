# DailyReport

macOS 26+ 个人工作日报管理软件。Swift 6.2 / SwiftUI / 系统 SQLite3，无第三方依赖，无网络服务。

## 构建和运行

安装 Xcode 26，并确保 `swift --version` 为 6.2 或更新。打开 `Package.swift`，选择 DailyReport executable scheme，运行；也可以在仓库根目录执行：

```bash
swift build
swift test
bash scripts/package.sh
open Dist/DailyReport.app
# 可选：生成已签名、公证的 DMG
bash scripts/package.sh --dmg
```

默认打包使用 Developer ID Application 证书签名、Hardened Runtime，并通过 Apple Notary Service 公证；公证配置默认读取钥匙串中的 `AC_NOTARY`。首次使用前，需要在 Xcode/钥匙串中安装 Developer ID Application 证书，并配置公证凭证：

```bash
xcrun notarytool store-credentials "AC_NOTARY"
```

也可以通过 `--identity HASH` 指定签名证书 SHA-1，或通过 `--notary-profile NAME` 指定其他公证配置。仅需本机测试时可使用 `bash scripts/package.sh --unsigned`，该模式使用 ad-hoc 签名，不会公证。所有打包产物放在 `Dist` 下。

## 使用方式

启动进入当月日历，点击今天填写，历史日期只读，未来日期提示。顶部项目栏根据真实使用情况排序；在搜索框输入 Baf2 或 [Baf2] 可以创建项目。每个项目用一个文本编辑器，每行一条记录；使用上下按钮调整项目顺序，记录可直接通过文本剪切粘贴调整。今日工作和明日计划独立。复制按钮和预览共用格式化器。

项目目录完全可选，扫描一级非隐藏目录；取消配置不删除项目。项目删除采用逻辑停用以保护历史外键和名称快照。设置中可调整外观、日历和常用项目数量，并通过 SQLite Backup API 导出和恢复数据库。

默认数据库：`~/Library/Application Support/DailyReport/DailyReport.sqlite`。目录授权通过 security-scoped bookmark 存储，当前本地打包为非 sandbox 应用。

## 代码结构

- `Sources/DailyReportCore/Models.swift`：领域模型、项目名称规范化、日报纯文本生成。
- `Sources/DailyReportCore/Database.swift`：SQLite Actor、迁移、事务、项目统计、备份恢复。
- `Sources/DailyReportApp/AppModel.swift`：界面状态、自动保存、目录扫描、剪贴板。
- `Sources/DailyReportApp/DailyReportApp.swift`：入口、导航、退出保存、快捷键。
- `CalendarView.swift`、`ReportViews.swift`、`ManagementViews.swift`：日历、编辑、历史、项目管理、设置。
- `Tests/`：Swift Testing 核心测试。
- `docs/requirements.md`：原始需求。

## 实际验证和未完成验收

Linux Swift 6.2.1 执行 `swift test`，四组核心测试通过；所有 macOS UI Swift 源文件通过 `swiftc -frontend -parse` 语法检查。Linux 没有 SwiftUI/AppKit SDK，无法进行 macOS UI 类型检查、打包、运行、截图或验证键盘/焦点/缩放行为。需要在真实 Mac 上执行上述命令。GitHub 首次提交返回 403，尚未写入远端。

目前使用原生 SwiftPM 布局而非需求示意的完整文件夹层级；Repository/Service 的数据库功能集中在 DatabaseManager，自动保存集中于 AppModel；Liquid Glass 依赖系统原生组件默认外观。项目删除为可恢复停用，尚无独立的永久删除；目录别名冲突需要人工处理。未完全覆盖文档列出的所有预览场景和 UI 验收项。
