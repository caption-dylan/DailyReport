import SwiftUI
import DailyReportCore
struct CalendarView: View {
    @Bindable var model:AppModel
    @FocusState private var searchFocused: Bool
    private var trimmedQuery: String {
        model.calendarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    @Environment(\.reportContentWidth) private var width
    private var compact: Bool { width < Design.compactThreshold }
    @State private var month=Date.now
    @State private var jump = false

    init(model: AppModel) {
        self.model = model
    }
    var calendar:Calendar { var c=Calendar(identifier:.gregorian); c.firstWeekday=model.firstWeekday; return c }
    var start:Date { calendar.dateInterval(of:.month,for:month)?.start ?? month }
    var days:[Date?] { let leading=(calendar.component(.weekday,from:start)-calendar.firstWeekday+7)%7; let range=calendar.range(of:.day,in:.month,for:start) ?? 1..<32; var a=Array<Date?>(repeating:nil,count:leading); a += range.map { calendar.date(byAdding:.day,value:$0-1,to:start) }; while a.count%7 != 0 { a.append(nil) }; return a }
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 16) {
            searchField
            if !trimmedQuery.isEmpty {
                CalendarReportSearchResults(model: model, query: trimmedQuery)
            } else {
                monthHeader
                weekdayHeader
                monthGrid
            }
        }
        .padding(Design.inset(for: width))
        .background(Design.canvas)
        .onChange(of: model.calendarSearchFocus) { _, _ in searchFocused = true }
    }

    private var monthHeader: some View {
        HStack(spacing: compact ? 5 : 10) {
            Button { jump.toggle() } label: {
                HStack(spacing: 5) {
                    Text(month.formatted(.dateTime.year().month(.wide)))
                        .font(compact ? .headline : .title2.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .modifier(HoverButton())
            .help("跳转年月")
            .popover(isPresented: $jump) {
                DatePicker("跳转年月", selection: $month, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding()
                    .onChange(of: month) { jump = false }
            }
            WindowZoomSpacer()
            HStack(spacing: 2) {
                Button { shift(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 28, height: 28)
                }.help("上个月").accessibilityLabel("上个月").modifier(HoverButton())
                Button { shift(1) } label: {
                    Image(systemName: "chevron.right").frame(width: 28, height: 28)
                }.help("下个月").accessibilityLabel("下个月").modifier(HoverButton())
            }
            .buttonStyle(.plain)
            Button("今天") { month = .now }
            Button { Task { await model.open(model.today) } } label: {
                Label("填写今日日报", systemImage: "square.and.pencil")
                    .labelStyle(AdaptiveLabelStyle(compact: compact))
            }
            .buttonStyle(.borderedProminent)
            .help("填写今日日报")
        }
    }

    private var weekdayHeader: some View {
        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        return HStack(spacing: Design.calendarGap) {
            ForEach(0..<7) { i in
                Text("周" + weekdays[(i + calendar.firstWeekday - 1) % 7])
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var monthGrid: some View {
        let dates = days
        let rows = max(1, dates.count / 7)
        return GeometryReader { geo in
            // Reserve a small scroll-content inset and size the actual cell label,
            // not an outer frame that can center and clip an oversized button.
            let edgeInset: CGFloat = 2
            let minimumHeight: CGFloat = compact ? 46 : 78
            let height = max(minimumHeight,
                             floor((geo.size.height - 2 * edgeInset - CGFloat(rows - 1) * Design.calendarGap) / CGFloat(rows)))
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: Design.calendarGap), count: 7),
                          spacing: Design.calendarGap) {
                    ForEach(dates.indices, id: \.self) { i in
                        if let date = dates[i] {
                            let key = LocalDay.key(date)
                            DayCell(date: date, key: key, today: model.today, report: model.reports[key],
                                    showNames: model.previewNames, showCount: model.previewCount, compact: compact,
                                    height: height) {
                                Task { await model.open(key) }
                            }
                            .help(key > model.today ? "未到填写时间" : LocalDay.editable(key, today: model.today) ? "可填写或修改日报" : "历史日报 · 只读")
                        } else {
                            Color.clear.frame(height: height)
                        }
                    }
                }
                .padding(.vertical, edgeInset)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("搜索全部日报、项目或日期", text: $model.calendarSearchQuery)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .accessibilityLabel("全局日报搜索")
                .onExitCommand {
                    model.calendarSearchQuery = ""
                    searchFocused = false
                }
            if !model.calendarSearchQuery.isEmpty {
                Button {
                    model.calendarSearchQuery = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("清除搜索")
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 32)
        .background(Design.surface, in: RoundedRectangle(cornerRadius: Design.controlRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Design.controlRadius)
                .strokeBorder(searchFocused ? Color.accentColor : Design.separator,
                              lineWidth: searchFocused ? 1.5 : 1)
        }
    }
    func shift(_ n:Int){if let d=calendar.date(byAdding:.month,value:n,to:month){month=d}}
}
struct DayCell: View {
    let date: Date, key: String, today: String, report: Report?, showNames: Bool, showCount: Bool
    let compact: Bool
    let height: CGFloat
    var action: () -> Void
    // A two-line preview needs more room than a one-line preview.
    private var previewLineLimit: Int { height >= 96 ? 2 : 1 }
    private var isToday: Bool { key == today }
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: compact ? 3 : 4) {
                HStack(spacing: 2) {
                    Text(date.formatted(.dateTime.day()))
                        .font(.system(size: compact ? 13 : 16, weight: isToday ? .bold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(key > today ? Color.secondary : Color.primary)
                    Spacer(minLength: 0)
                    if report != nil {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: compact ? 10 : 12))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                }
                .layoutPriority(2)
                if let report, !compact {
                    Text("\(report.projectCount) 个项目" + (showCount ? " · \(report.itemCount) 条" : ""))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .layoutPriority(1)
                    if showNames {
                        Text(report.valid.map(\.name).uniqued().prefix(2).joined(separator: " / "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(previewLineLimit)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, compact ? 5 : 10)
            .padding(.vertical, compact ? 5 : 8)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: height, alignment: .topLeading)
            .clipped()
            .background(isToday ? Color.accentColor.opacity(0.10) : Design.surface,
                        in: RoundedRectangle(cornerRadius: Design.controlRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Design.controlRadius)
                    .strokeBorder(isToday ? Color.accentColor : Design.separator.opacity(0.55),
                                  lineWidth: isToday ? 1.5 : 0.5)
            }
            .overlay {
                if hovered {
                    RoundedRectangle(cornerRadius: Design.controlRadius)
                        .fill(Color.primary.opacity(0.07))
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(height: height, alignment: .topLeading)
        .onHover { hovered = $0 }
        .accessibilityLabel(key + (isToday ? "，今天" : "") + (report.map {
            "，已填写，\($0.projectCount) 个项目，\($0.itemCount) 条记录"
        } ?? "，未填写"))
    }
}
private extension Array where Element:Hashable { func uniqued()->[Element]{var seen=Set<Element>();return filter{seen.insert($0).inserted}} }
