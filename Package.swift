// swift-tools-version: 6.0
import PackageDescription
var products: [Product] = [.library(name: "DailyReportCore", targets: ["DailyReportCore"])]
var targets: [Target] = [
    .systemLibrary(name: "CSQLite", pkgConfig: "sqlite3", providers: [.apt(["libsqlite3-dev"])]),
    .target(name: "DailyReportCore", dependencies: ["CSQLite"]),
    .testTarget(name: "DailyReportCoreTests", dependencies: ["DailyReportCore"])
]
#if os(macOS)
products.append(.executable(name: "DailyReport", targets: ["DailyReportApp"]))
targets.append(.executableTarget(name: "DailyReportApp", dependencies: ["DailyReportCore"]))
#endif
let package = Package(name: "DailyReport", platforms: [.macOS("26.0")], products: products, targets: targets, swiftLanguageModes: [.v6])
