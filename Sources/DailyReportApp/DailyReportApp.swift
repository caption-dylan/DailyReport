import SwiftUI
import AppKit
import Combine
import DailyReportCore

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply { guard let model,model.dirty else{return .terminateNow}; Task { let ok=await model.flush(); sender.reply(toApplicationShouldTerminate:ok) }; return .terminateLater }
}
@main struct DailyReportApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel?
    @State private var failure: String?
    var body: some Scene {
        WindowGroup("DailyReport", id:"main") {
            Group { if let model { RootView(model:model).preferredColorScheme(model.colorScheme) } else if let failure { ContentUnavailableView("无法打开数据库",systemImage:"exclamationmark.triangle",description:Text(failure)) } else { ProgressView().task { boot() } } }
                .frame(minWidth:350,minHeight:540)
        }.defaultSize(width:1180,height:780)
        .windowResizability(.contentMinSize)
        .windowBackgroundDragBehavior(.enabled)
        .commands {
            CommandGroup(replacing:.newItem) { Button("填写今日日报") { if let model { Task { await model.open(model.today) } } }.keyboardShortcut("n") }
            CommandGroup(after:.saveItem) { Button("立即保存") { if let model { Task { _=await model.flush() } } }.keyboardShortcut("s").disabled(model?.editing != true) }
            CommandMenu("日报") {
                Button("搜索项目") { model?.picker=true }.keyboardShortcut("a",modifiers:[.command,.shift]).disabled(model?.editing != true)
                Button("复制完整日报") { if let model { Task { await model.copy() } } }.keyboardShortcut("c",modifiers:[.command,.shift]).disabled(model?.selected == nil)
                Button("搜索") {
                    guard let model else { return }
                    if model.page == .calendar, model.selected == nil {
                        model.calendarSearchFocus += 1
                    } else if model.editing {
                        model.picker = true
                    }
                }
                .keyboardShortcut("f")
                .disabled(!(model.map { ($0.page == .calendar && $0.selected == nil) || $0.editing } ?? false))
                Button("设置") { if let model { Task { await model.navigate(.settings) } } }.keyboardShortcut(",")
            }
        }
    }
    @MainActor private func boot() { guard model == nil else{return}; do { let base=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true).appendingPathComponent("DailyReport"); let m=AppModel(db:try DatabaseManager(url:base.appendingPathComponent("DailyReport.sqlite"))); model=m; delegate.model=m; Task{await m.start()} } catch { failure=error.localizedDescription } }
}
enum Design {
    static let padding: CGFloat = 24
    static let spacing: CGFloat = 12
    static let radius: CGFloat = 8
    static let compactThreshold: CGFloat = 660
    static let sidebarThreshold: CGFloat = 780
    static let tableThreshold: CGFloat = 720

    static func inset(for width: CGFloat) -> CGFloat {
        width < compactThreshold ? 12 : padding
    }
}

private struct ContentWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 900
}

extension EnvironmentValues {
    var reportContentWidth: CGFloat {
        get { self[ContentWidthKey.self] }
        set { self[ContentWidthKey.self] = newValue }
    }
}

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width < Design.sidebarThreshold {
                detail
                    .toolbar {
                        ToolbarItem(placement: .navigation) {
                            compactNavigation
                        }
                    }
            } else {
                NavigationSplitView {
                    List {
                        ForEach(AppModel.Page.allCases, id: \.self) { page in
                            Button {
                                Task { await model.navigate(page) }
                            } label: {
                                Label(page.rawValue, systemImage: page.icon)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 5)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(model.page == page ? Color.accentColor.opacity(0.14) : Color.clear)
                        }
                    }
                    .navigationSplitViewColumnWidth(min: 165, ideal: 185, max: 220)
                } detail: {
                    detail
                }
                .toolbar(removing: .sidebarToggle)
            }
        }
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                Label(toast, systemImage: "info.circle").padding(12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 12).padding(.bottom, 20)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                if !Task.isCancelled { await model.tick() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.tick() }
        }
    }

    // Native toolbar placement keeps the traffic lights, navigation and
    // current page title in the same titlebar row at the 350pt minimum width.
    private var compactNavigation: some View {
        HStack(spacing: 4) {
            ForEach(AppModel.Page.allCases, id: \.self) { page in
                Button {
                    Task { await model.navigate(page) }
                } label: {
                    Image(systemName: page.icon)
                        .frame(width: 28, height: 26)
                        .foregroundStyle(model.page == page ? Color.accentColor : Color.primary)
                        .background(model.page == page ? Color.accentColor.opacity(0.12) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .modifier(HoverButton())
                .help(page.rawValue)
                .accessibilityLabel(page.rawValue)
                .accessibilityAddTraits(model.page == page ? .isSelected : [])
            }
            Text(model.page.rawValue)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, 4)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var detail: some View {
        GeometryReader { geometry in
            Group {
                switch model.page {
                case .calendar:
                    if model.selected == nil { CalendarView(model: model) }
                    else if model.editing { ReportEditor(model: model).id(model.selected) }
                    else { ReportDetail(model: model) }
                case .projects: ProjectManagement(model: model)
                case .settings: SettingsView(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.reportContentWidth, geometry.size.width)
        }
    }
}
struct HoverButton: ViewModifier { @State private var hover=false; func body(content:Content)->some View { content.background(hover ? Color.primary.opacity(0.06):Color.clear,in:RoundedRectangle(cornerRadius:Design.radius)).onHover{hover=$0} } }

// Reuse empty space in existing page headers as a zoom target. No extra
// title bar or transparent overlay is inserted over interactive controls.
struct WindowZoomSpacer: View {
    var body: some View {
        Spacer(minLength: 8)
            .frame(minHeight: 24)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { NSApp.keyWindow?.zoom(nil) }
            .simultaneousGesture(WindowDragGesture())
    }
}


/// Keep the accessible label even when only the symbol fits.
struct AdaptiveLabelStyle: LabelStyle {
    let compact: Bool
    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if compact {
            Label(configuration).labelStyle(.iconOnly)
        } else {
            Label(configuration).labelStyle(.titleAndIcon)
        }
    }
}
