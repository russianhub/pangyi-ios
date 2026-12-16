import PangyiCore
import SwiftUI

struct StudyStatisticsView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var summary = StudyStatisticsSummary(
        totalSaved: 0, wordCount: 0, sentenceCount: 0, dueCount: 0,
        masteredCount: 0, totalReviews: 0, checkInDays: 0, currentStreak: 0
    )

    var body: some View {
        List {
            Section(ru ? "Прогресс освоения" : "熟练度概览") {
                let ratio = summary.totalSaved > 0 ? Double(summary.masteredCount) / Double(summary.totalSaved) : 0
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(ru ? "Освоено слов и фраз" : "已熟练占比")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(Int((ratio * 100).rounded()))%")
                            .font(.subheadline.monospacedDigit().bold())
                            .foregroundStyle(.green)
                    }
                    ProgressView(value: ratio)
                        .tint(.green)
                    Text(ru ? "\(summary.masteredCount) из \(summary.totalSaved) · к повторению сегодня: \(summary.dueCount)" : "已熟练 \(summary.masteredCount) / \(summary.totalSaved) 条 · 今日待复习 \(summary.dueCount) 条")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section(ru ? "Локальная сводка" : "本机学习统计（实时计算）") {
                statRow(ru ? "Всего в избранном" : "累计收藏条目", "\(summary.totalSaved)")
                statRow(ru ? "Слова" : "词汇条目", "\(summary.wordCount)")
                statRow(ru ? "Предложения" : "例句条目", "\(summary.sentenceCount)")
                statRow(ru ? "К повторению сегодня" : "今日待复习", "\(summary.dueCount)")
                statRow(ru ? "Освоено (≥3 повторения)" : "已熟练（复习 ≥ 3 次）", "\(summary.masteredCount)")
                statRow(ru ? "Всего повторений" : "累计复习次数", "\(summary.totalReviews)")
            }

            Section(ru ? "Регулярность" : "打卡记录") {
                statRow(ru ? "Дней с отметкой" : "累计打卡天数", "\(summary.checkInDays)")
                statRow(ru ? "Текущая серия" : "当前连续打卡", "\(summary.currentStreak) 天")
            }

            Section {
                Text(ru ? "Статистика рассчитывается исключительно из локальных записей на этом устройстве." : "以上数据全部由本机学习记录实时统计，不上传服务器。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(ru ? "Статистика" : "学习统计")
        .accessibilityIdentifier("screen.statistics")
        .onAppear(perform: refresh)
    }

    private func refresh() {
        let dates = StudyRecordsEngine.loadCheckInDates()
        summary = StudyRecordsEngine.computeStatistics(
            items: store.allItems(),
            dueItems: store.dueItems(),
            checkInDates: dates
        )
    }

    private func statRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(.secondary)
        }
    }
}

struct CheckInView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var dates: [String] = []

    private var todayKey: String { StudyRecordsEngine.dayKey(for: Date()) }
    private var checkedInToday: Bool { dates.contains(todayKey) }
    private var streak: Int { StudyRecordsEngine.currentStreak(dates: dates) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(ru ? "Серия: \(streak) дн." : "当前连续打卡：\(streak) 天")
                        .font(.title2.bold())
                    Text(ru ? "Всего отметок на устройстве: \(dates.count)" : "本机累计打卡：\(dates.count) 天")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Button {
                        dates = StudyRecordsEngine.recordCheckIn()
                        let summary = StudyRecordsEngine.computeStatistics(
                            items: store.allItems(),
                            dueItems: store.dueItems(),
                            checkInDates: dates
                        )
                        StudyRecordsEngine.exportWidgetSnapshot(summary: summary, checkedInToday: true)
                    } label: {
                        Label(
                            checkedInToday ? (ru ? "Сегодня уже отмечено" : "今日已完成打卡") : (ru ? "Отметиться сегодня" : "立即完成今日打卡"),
                            systemImage: checkedInToday ? "checkmark.seal.fill" : "calendar.badge.plus"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(checkedInToday)
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 10) {
                    Text(ru ? "Последние 14 дней" : "近 14 天打卡日历")
                        .font(.headline)
                    let recentDays = Self.recentDayCells(dates: dates)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 8) {
                        ForEach(recentDays, id: \.key) { cell in
                            VStack(spacing: 3) {
                                Text(cell.dayLabel)
                                    .font(.caption.monospacedDigit().weight(cell.isToday ? .bold : .regular))
                                    .frame(width: 32, height: 32)
                                    .background(
                                        Circle()
                                            .fill(cell.checked ? Color.green.opacity(0.85) : Color.secondary.opacity(0.12))
                                    )
                                    .overlay(
                                        Circle()
                                            .stroke(cell.isToday ? Color("PangyiAccent") : Color.clear, lineWidth: 2)
                                    )
                                    .foregroundStyle(cell.checked ? .white : .primary)
                            }
                        }
                    }
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 8) {
                    Text(ru ? "История отметок (локально)" : "近期本机打卡日期")
                        .font(.headline)
                    if dates.isEmpty {
                        Text(ru ? "Отметок пока нет." : "暂无打卡记录，点击上方按钮开始第 1 天。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(dates.reversed().prefix(14), id: \.self) { day in
                            HStack {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                Text(day).font(.subheadline.monospacedDigit())
                                Spacer()
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
            .padding()
        }
        .navigationTitle(ru ? "Ежедневная отметка" : "学习打卡")
        .accessibilityIdentifier("screen.checkIn")
        .onAppear { dates = StudyRecordsEngine.loadCheckInDates() }
    }

    private struct DayCell {
        let key: String
        let dayLabel: String
        let checked: Bool
        let isToday: Bool
    }

    private static func recentDayCells(dates: [String]) -> [DayCell] {
        let cal = Calendar(identifier: .gregorian)
        let today = Date()
        let todayKey = StudyRecordsEngine.dayKey(for: today)
        let set = Set(dates)
        return (0..<14).reversed().compactMap { offset in
            guard let date = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let key = StudyRecordsEngine.dayKey(for: date)
            let dayNum = cal.component(.day, from: date)
            return DayCell(key: key, dayLabel: "\(dayNum)", checked: set.contains(key), isToday: key == todayKey)
        }
    }
}

struct RewardsView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var tasks: [StudyRewardTask] = []

    var body: some View {
        List {
            Section(ru ? "Локальные задания и награды" : "本机任务与成就") {
                ForEach(tasks) { task in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: task.isCompleted ? "rosette" : "circle.dashed")
                                .foregroundStyle(task.isCompleted ? .orange : .secondary)
                            Text(task.titleZh).font(.headline)
                            Spacer()
                            Text("\(task.current)/\(task.target)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(task.isCompleted ? .green : .secondary)
                        }
                        Text(task.descriptionZh).font(.caption).foregroundStyle(.secondary)
                        ProgressView(value: Double(task.current), total: Double(max(task.target, 1)))
                            .tint(task.isCompleted ? .green : .accentColor)
                    }
                    .padding(.vertical, 4)
                }
            }
            Section {
                Text(ru ? "Прогресс заданий вычисляется из локального хранилища без сервера." : "任务进度直接从本机收藏、复习与打卡记录计算，不涉及积分充值或云端排行。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(ru ? "Задания и награды" : "任务奖励")
        .accessibilityIdentifier("screen.rewards")
        .onAppear(perform: refresh)
    }

    private func refresh() {
        let dates = StudyRecordsEngine.loadCheckInDates()
        let today = StudyRecordsEngine.dayKey(for: Date())
        let summary = StudyRecordsEngine.computeStatistics(
            items: store.allItems(),
            dueItems: store.dueItems(),
            checkInDates: dates
        )
        tasks = StudyRecordsEngine.computeRewards(summary: summary, checkedInToday: dates.contains(today))
    }
}

struct WidgetsPreviewView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var snapshot = WidgetSnapshot(savedCount: 0, dueCount: 0, streakDays: 0, checkedInToday: false, updatedAtISO: "")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill").foregroundStyle(.blue)
                    Text(ru
                         ? "Системный Widget Extension ещё не подключён к проекту. Ниже показан предпросмотр виджета внутри приложения и локальный JSON-экспорт данных."
                         : "当前工程尚未接入系统小组件（Widget Extension），因此暂无法直接在 iOS 主屏幕搜索到旁译小组件。下方提供 App 内小组件预览与可供后续小组件读取的本机数据出口。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))

                Text(ru ? "Предпросмотр виджета (App)" : "App 内小组件样式预览")
                    .font(.headline)

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("旁译", systemImage: "book.closed.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.white.opacity(0.9))
                        Spacer(minLength: 4)
                        Text("\(snapshot.dueCount)")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                        Text(ru ? "К повторению" : "今日待复习")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding()
                    .frame(maxWidth: .infinity, minHeight: 130, alignment: .leading)
                    .background(
                        LinearGradient(colors: [Color(red: 0.16, green: 0.38, blue: 0.89), Color(red: 0, green: 0.60, blue: 0.64)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 20)
                    )

                    VStack(alignment: .leading, spacing: 8) {
                        Text(ru ? "Сводка дня" : "今日进度")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        HStack {
                            Text(ru ? "Избранное" : "收藏")
                            Spacer()
                            Text("\(snapshot.savedCount)").bold().monospacedDigit()
                        }.font(.subheadline)
                        HStack {
                            Text(ru ? "Серия" : "连卡")
                            Spacer()
                            Text("\(snapshot.streakDays) 天").bold().monospacedDigit()
                        }.font(.subheadline)
                        HStack {
                            Text(ru ? "Сегодня" : "今日打卡")
                            Spacer()
                            Text(snapshot.checkedInToday ? "✓" : "未打卡").foregroundStyle(snapshot.checkedInToday ? .green : .secondary)
                        }.font(.subheadline)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, minHeight: 130, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(ru ? "Как добавить виджет (после подключения Widget Extension)" : "iOS 主屏幕添加步骤说明")
                        .font(.headline)
                    Text("1. 长按 iOS 主屏幕空白处，点击左上角「编辑」→「添加小组件」。")
                        .font(.footnote)
                    Text("2. 接入 Widget Extension 后，在列表搜索「旁译」并选择小号或中号卡片。")
                        .font(.footnote)
                    Text("3. 小组件将直接读取本机导出的 WidgetSnapshot 数据，无需联网。")
                        .font(.footnote)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(ru ? "Локальный экспорт данных (WidgetSnapshot)" : "主屏幕数据出口（本机已同步写入）")
                            .font(.headline)
                        Spacer()
                        Button(ru ? "Обновить" : "刷新数据") { refresh() }
                            .font(.caption)
                    }
                    Text(snapshot.encodedJSON())
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding()
        }
        .navigationTitle(ru ? "Виджеты" : "桌面小组件")
        .accessibilityIdentifier("screen.widgets")
        .onAppear(perform: refresh)
    }

    private func refresh() {
        let dates = StudyRecordsEngine.loadCheckInDates()
        let today = StudyRecordsEngine.dayKey(for: Date())
        let summary = StudyRecordsEngine.computeStatistics(
            items: store.allItems(),
            dueItems: store.dueItems(),
            checkInDates: dates
        )
        snapshot = StudyRecordsEngine.exportWidgetSnapshot(summary: summary, checkedInToday: dates.contains(today))
    }
}
