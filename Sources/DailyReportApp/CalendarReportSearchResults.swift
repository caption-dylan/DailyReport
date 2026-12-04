import SwiftUI
import DailyReportCore

/// Searching the existing report cache avoids database reads on each keystroke.
struct CalendarReportSearchResults: View {
    var model: AppModel
    let query: String

    private struct Request: Equatable, Sendable {
        let query: String
        let reports: [String: Report]
    }

    @State private var completed: Request?
    @State private var matches: [ReportKeywordMatch] = []

    var body: some View {
        let request = Request(query: query, reports: model.reports)
        Group {
            if completed != request {
                ProgressView("正在搜索…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if matches.isEmpty {
                ContentUnavailableView("未找到相关日报", systemImage: "magnifyingglass",
                                       description: Text("尝试其他项目名称、关键词或日期"))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(matches.count) 条匹配 · 全部历史日报")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(matches) { match in
                                Button {
                                    Task { await model.open(match.date) }
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                                            Text(match.date).font(.caption).foregroundStyle(.secondary)
                                            Text(match.section.title).font(.caption).foregroundStyle(.secondary)
                                            Spacer(minLength: 0)
                                            Image(systemName: "chevron.right")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(match.projectName).font(.headline)
                                            .lineLimit(1)
                                        Text(match.excerpt)
                                            .font(.callout)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(3)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .modifier(HoverButton())
                                .background(Color.primary.opacity(0.035),
                                            in: RoundedRectangle(cornerRadius: Design.radius))
                                .help("打开 \(match.date) 日报")
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: request) {
            // Debounce typing, then do the history scan off the main actor.
            do {
                try await Task.sleep(for: .milliseconds(180))
            } catch { return }

            let worker = Task.detached(priority: .userInitiated) {
                ReportKeywordSearch.search(reports: request.reports, query: request.query)
            }
            let found = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled else { return }
            matches = found
            completed = request
        }
    }
}
