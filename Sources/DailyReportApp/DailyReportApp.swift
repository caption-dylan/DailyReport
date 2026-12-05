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
            CommandMenu("导航") {
                ForEach(AppModel.Page.allCases, id: \.self) { page in
                    Button(page.rawValue) {
                        if let model { Task { await model.navigate(page) } }
                    }
                    .disabled(model == nil)
                }
            }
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
    static let radius: CGFloat = 10
    static let controlRadius: CGFloat = 7
    static let navigationTarget: CGFloat = 30
    static let navigationSpacing: CGFloat = 6
    static let sidebarRowHeight: CGFloat = 34
    static let sidebarInset: CGFloat = 10
    static let navigationSelectionOpacity = 0.14
    static let titlebarGap: CGFloat = 14
    static let calendarGap: CGFloat = 4

    // Semantic system colors respond to light, dark and increased contrast.
    static var canvas: Color { Color(nsColor: .windowBackgroundColor) }
    static var surface: Color { Color(nsColor: .controlBackgroundColor) }
    static var paper: Color { Color(nsColor: .textBackgroundColor) }
    static var separator: Color { Color(nsColor: .separatorColor) }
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
                        .sharedBackgroundVisibility(.hidden)
                    }
            } else {
                NavigationSplitView {
                    ScrollView {
                        NavigationItems(model: model, compact: false)
                            .padding(.horizontal, Design.sidebarInset)
                            .padding(.vertical, 8)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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

    // Keep the title and navigation visually independent, without an enclosing
    // shared glass pill. Retain native traffic lights and titlebar behavior.
    private var compactNavigation: some View {
        HStack(spacing: Design.titlebarGap) {
            NavigationItems(model: model, compact: true)
            Text(model.page.rawValue)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .fixedSize()
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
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
/// Both navigation layouts use one selection surface and identical button styling.
/// Move the persistent highlight, not the entire window or the page content.
private struct NavigationItems: View {
    var model: AppModel
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pages: [AppModel.Page] { AppModel.Page.allCases }
    private var selectionIndex: CGFloat {
        CGFloat(pages.firstIndex(of: model.page) ?? 0)
    }
    private var step: CGFloat {
        (compact ? Design.navigationTarget : Design.sidebarRowHeight) + Design.navigationSpacing
    }

    var body: some View {
        Group {
            if compact {
                HStack(spacing: Design.navigationSpacing) {
                    buttons
                }
                .background(alignment: .topLeading) {
                    selection
                        .frame(width: Design.navigationTarget, height: Design.navigationTarget)
                        .offset(x: selectionIndex * step)
                        .animation(reduceMotion ? nil : .snappy(duration: 0.22, extraBounce: 0), value: selectionIndex)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            } else {
                VStack(spacing: Design.navigationSpacing) {
                    buttons
                }
                .background(alignment: .topLeading) {
                    selection
                        .frame(height: Design.sidebarRowHeight)
                        .frame(maxWidth: .infinity)
                        .offset(y: selectionIndex * step)
                        .animation(reduceMotion ? nil : .snappy(duration: 0.22, extraBounce: 0), value: selectionIndex)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private var selection: some View {
        RoundedRectangle(cornerRadius: Design.controlRadius, style: .continuous)
            .fill(Color.accentColor.opacity(Design.navigationSelectionOpacity))
    }

    private var buttons: some View {
        ForEach(pages, id: \.self) { page in
            NavigationItem(page: page, selected: model.page == page, compact: compact) {
                Task { await model.navigate(page) }
            }
        }
    }
}

private struct NavigationItem: View {
    let page: AppModel.Page
    let selected: Bool
    let compact: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Group {
                if compact {
                    symbol
                        .frame(width: Design.navigationTarget, height: Design.navigationTarget)
                } else {
                    HStack(spacing: 9) {
                        symbol.frame(width: 20)
                        Text(page.rawValue)
                            .font(.body.weight(selected ? .semibold : .regular))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: Design.sidebarRowHeight)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(hovered && !selected ? Color.primary.opacity(0.085) : Color.clear,
                        in: RoundedRectangle(cornerRadius: Design.controlRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(page.rawValue)
        .accessibilityLabel(page.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var symbol: some View {
        Image(systemName: page.icon)
            .font(.system(size: 14, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
    }
}

struct HoverButton: ViewModifier { @State private var hover=false; func body(content:Content)->some View { content.background(hover ? Color.primary.opacity(0.085):Color.clear,in:RoundedRectangle(cornerRadius:Design.controlRadius)).onHover{hover=$0} } }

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
