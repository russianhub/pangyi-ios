import PangyiCore
import SwiftUI
import UIKit

struct StudyStatisticsView: View {
    let ru: Bool
    let store: StudyRepository
    @State private var selectedActivityDay: DailyActivityPoint? = nil

    @State private var summary = StudyStatisticsSummary(
        totalSaved: 0, wordCount: 0, sentenceCount: 0, dueCount: 0,
        masteredCount: 0, totalReviews: 0, checkInDays: 0, currentStreak: 0
    )
    @State private var bars: [StudyRecordsEngine.DailyActivityBar] = []
    @State private var weekTotal = 0
    @State private var heatmapActivity: [String: Int] = [:]
    @State private var selectedHeatmapKey: String? = nil

    private struct HeatmapDay: Identifiable {
        let id: String
        let count: Int
        let isToday: Bool
    }

    private var heatmapWeeks: [[HeatmapDay]] {
        let cal = Calendar(identifier: .gregorian)
        let today = cal.startOfDay(for: Date())
        let todayKey = StudyRecordsEngine.dayKey(for: today)
        // Build 12 weeks (84 days) ending today
        let totalDays = 84
        var days: [HeatmapDay] = []
        days.reserveCapacity(totalDays)
        for offset in stride(from: totalDays - 1, through: 0, by: -1) {
            let date = cal.date(byAdding: .day, value: -offset, to: today) ?? today
            let key = StudyRecordsEngine.dayKey(for: date)
            days.append(HeatmapDay(id: key, count: heatmapActivity[key] ?? 0, isToday: key == todayKey))
        }
        var weeks: [[HeatmapDay]] = []
        for col in 0..<12 {
            let start = col * 7
            let end = min(start + 7, days.count)
            weeks.append(Array(days[start..<end]))
        }
        return weeks
    }

    private func heatmapColor(for count: Int) -> Color {
        switch count {
        case 0: return Color.secondary.opacity(0.14)
        case 1...2: return Color.green.opacity(0.38)
        case 3...5: return Color.green.opacity(0.68)
        default: return Color.green
        }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ru ? "Тепловая карта (12 недель)" : "近 12 周俄语学习热力图")
                                .font(.headline)
                            Text(
                                selectedHeatmapKey.map { key in
                                    let cnt = heatmapActivity[key] ?? 0
                                    return ru ? "\(key): \(cnt) действий" : "\(key)：学习 \(cnt) 次"
                                } ?? (ru ? "Нажмите на клетку, чтобы увидеть дату" : "轻点任意热力方块查看当日学习记录")
                            )
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(selectedHeatmapKey != nil ? Color("PangyiAccent") : .secondary)
                        }
                        Spacer()
                        if summary.currentStreak > 0 {
                            Label(ru ? "\(summary.currentStreak) дн." : "\(summary.currentStreak)天连胜", systemImage: "flame.fill")
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(Array(heatmapWeeks.enumerated()), id: \.offset) { _, week in
                                VStack(spacing: 4) {
                                    ForEach(week) { cell in
                                        let isPicked = selectedHeatmapKey == cell.id
                                        Button {
                                            selectedHeatmapKey = cell.id
                                            if AppPreferencesStore.load().hapticsEnabled {
                                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            }
                                        } label: {
                                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                                .fill(heatmapColor(for: cell.count))
                                                .frame(width: 16, height: 16)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                                        .strokeBorder(
                                                            isPicked ? Color.orange : (cell.isToday ? Color("PangyiAccent") : .clear),
                                                            lineWidth: isPicked || cell.isToday ? 1.5 : 0
                                                        )
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    HStack(spacing: 6) {
                        Text(ru ? "Меньше" : "少")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        ForEach([0, 1, 3, 6], id: \.self) { level in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(heatmapColor(for: level))
                                .frame(width: 11, height: 11)
                        }
                        Text(ru ? "Больше" : "多")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        ShareLink(item: StudyRecordsEngine.makeCheckInShareText(streak: summary.currentStreak, totalDays: summary.checkInDays, ru: ru)) {
                            Label(ru ? "Поделиться" : "分享战报", systemImage: "square.and.arrow.up")
                                .font(.caption.bold())
                                .foregroundStyle(Color("PangyiAccent"))
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            Section(ru ? "Активность за 14 дней (локально)" : "近 14 天本机学习次数") {
                let maxCount = max(1, bars.map(\.count).max() ?? 1)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(bars) { bar in
                            VStack(spacing: 4) {
                                Text(bar.count > 0 ? "\(bar.count)" : "")
                                    .font(.system(size: 9).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(bar.isToday ? Color("PangyiAccent") : (bar.count > 0 ? Color.blue.opacity(0.75) : Color.secondary.opacity(0.18)))
                                    .frame(height: max(6, CGFloat(bar.count) / CGFloat(maxCount) * 76))
                                Text(bar.dayNumber)
                                    .font(.system(size: 9).monospacedDigit())
                                    .foregroundStyle(bar.isToday ? Color("PangyiAccent") : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 112, alignment: .bottom)
                    HStack {
                        Text(ru ? "Итого за эту неделю" : "本周合计学习次数")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(ru ? "\(weekTotal)" : "\(weekTotal) 次")
                            .font(.subheadline.monospacedDigit().bold())
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    .padding(.top, 2)
                    Text(ru ? "Данные сохраняются в UserDefaults и не отправляются на сервер." : "按本机 UserDefaults 每日学习次数实时绘制，不上传服务器。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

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

            Section(ru ? "Активность за последние 14 дней" : "最近 14 天学习次数（无记录显示 0）") {
                let points = StudyRecordsEngine.recent14DaysActivity(
                    activity: StudyRecordsEngine.loadDailyStudyActivity()
                )
                let maxVal = max(1, points.map(\.count).max() ?? 1)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(points) { pt in
                            Button {
                                selectedActivityDay = pt
                            } label: {
                                VStack(spacing: 4) {
                                    Text("\(pt.count)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(pt.count > 0 ? .primary : .secondary)
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(selectedActivityDay?.id == pt.id ? Color.orange : (pt.count > 0 ? Color("PangyiAccent") : Color.secondary.opacity(0.2)))
                                        .frame(width: 18, height: max(6, CGFloat(pt.count) / CGFloat(maxVal) * 64))
                                    Text(pt.dayLabel)
                                        .font(.system(size: 9).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
                if let picked = selectedActivityDay {
                    Text(ru ? "Выбранный день \(picked.id): \(picked.count) занятий" : "已选日期 \(picked.id)：学习 \(picked.count) 次")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.primary)
                }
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
        let activity = StudyRecordsEngine.loadDailyStudyActivity()
        heatmapActivity = activity
        bars = StudyRecordsEngine.recent14DayActivity(activity: activity)
        weekTotal = StudyRecordsEngine.currentWeekTotal(activity: activity)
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
    @State private var displayedYear: Int = Calendar(identifier: .gregorian).component(.year, from: Date())
    @State private var displayedMonth: Int = Calendar(identifier: .gregorian).component(.month, from: Date())
    @State private var selectedDayKey: String? = nil

    private var todayKey: String { StudyRecordsEngine.dayKey(for: Date()) }

    private func shiftMonth(by delta: Int) {
        var comps = DateComponents()
        comps.year = displayedYear
        comps.month = displayedMonth
        comps.day = 1
        let cal = Calendar(identifier: .gregorian)
        if let base = cal.date(from: comps),
           let shifted = cal.date(byAdding: .month, value: delta, to: base) {
            displayedYear = cal.component(.year, from: shifted)
            displayedMonth = cal.component(.month, from: shifted)
        }
    }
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
                    Text(ru ? "Отметка доступна только за сегодняшний день (прошедшие дни отметить нельзя)." : "规则说明：仅可记录今天，不支持补记昨天或提前打卡。")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button {
                        let now = Date()
                        guard StudyRecordsEngine.canRecordCheckIn(for: now, today: now) else { return }
                        dates = StudyRecordsEngine.recordCheckIn(date: now)
                        StudyRecordsEngine.recordDailyStudyActivity(count: 1, date: now)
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

                    ShareLink(item: StudyRecordsEngine.makeCheckInShareText(streak: streak, totalDays: dates.count, ru: ru)) {
                        Label(ru ? "Поделиться текстом (без сервера)" : "分享打卡文案（纯文本，不含服务器）", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Button {
                            shiftMonth(by: -1)
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.subheadline.weight(.semibold))
                                .padding(6)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(ru ? "Предыдущий месяц" : "上一个月")

                        Spacer()

                        Text(String(format: "%04d-%02d", displayedYear, displayedMonth))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.primary)

                        Spacer()

                        Button {
                            shiftMonth(by: 1)
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.subheadline.weight(.semibold))
                                .padding(6)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(ru ? "Следующий месяц" : "下一个月")
                    }

                    let weekdays = ru ? ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"] : ["一", "二", "三", "四", "五", "六", "日"]
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 8) {
                        ForEach(weekdays, id: \.self) { wd in
                            Text(wd)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        let grid = StudyRecordsEngine.monthGridDays(
                            year: displayedYear,
                            month: displayedMonth,
                            checkInDates: dates
                        )
                        ForEach(0..<grid.leadingEmptySlots, id: \.self) { _ in
                            Color.clear.frame(height: 32)
                        }
                        ForEach(grid.days) { cell in
                            let isSelected = selectedDayKey == cell.id
                            Button {
                                selectedDayKey = cell.id
                            } label: {
                                Text("\(cell.dayNumber)")
                                    .font(.caption.monospacedDigit().weight(cell.isToday ? .bold : .regular))
                                    .frame(width: 32, height: 32)
                                    .background(
                                        Circle()
                                            .fill(cell.isCheckedIn ? Color.green : Color.secondary.opacity(0.16))
                                    )
                                    .overlay(
                                        Circle()
                                            .stroke(isSelected ? Color.orange : (cell.isToday ? Color("PangyiAccent") : Color.clear), lineWidth: 2)
                                    )
                                    .foregroundStyle(cell.isCheckedIn ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let pickedKey = selectedDayKey {
                        let dayCount = StudyRecordsEngine.loadDailyStudyActivity()[pickedKey] ?? 0
                        Text(ru ? "\(pickedKey): \(dayCount) занятий" : "\(pickedKey) 当日学习次数：\(dayCount) 次")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }

                    if dates.isEmpty {
                        Text(ru ? "Отметок в календаре пока нет: нажмите «Отметиться сегодня» выше, чтобы зажечь первый день." : "打卡月历还没有任何记录：点击上方「立即完成今日打卡」，点亮你的第一天。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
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
    @State private var localPoints = 0

    var body: some View {
        List {
            Section(ru ? "Локальные баллы (только на устройстве)" : "本机学习积分（无商城、无联网）") {
                HStack {
                    Label(ru ? "Накоплено баллов" : "当前本机积分", systemImage: "star.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                    Spacer()
                    Text("\(localPoints)")
                        .font(.title3.bold().monospacedDigit())
                        .foregroundStyle(Color("PangyiAccent"))
                }
                Text(ru ? StudyRecordsEngine.localPointsFormulaRu : StudyRecordsEngine.localPointsFormulaZh)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                let doneCount = tasks.filter(\.isCompleted).count
                HStack {
                    Text(ru ? "Выполнено вех: \(doneCount)/\(tasks.count)" : "已达成里程碑：\(doneCount) / \(tasks.count)")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button(ru ? "Обновить" : "立即刷新") { refresh() }
                        .font(.caption)
                }
            }

            Section(ru ? "Задания на сегодня (вычисляются из записей)" : "今日 3 项自动推导任务（无手动勾选）") {
                let todayTasks = StudyRecordsEngine.deriveTodayTasks(
                    checkInDates: StudyRecordsEngine.loadCheckInDates(),
                    reviewedToday: StudyRecordsEngine.hasReviewedToday(),
                    spellingAnsweredToday: StudyRecordsEngine.hasAnsweredSpellingToday()
                )
                ForEach(todayTasks) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(item.isCompleted ? .green : .secondary)
                        Text(ru ? item.titleRu : item.titleZh)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(item.isCompleted ? (ru ? "Выполнено" : "已完成") : (ru ? "Ожидает" : "未完成"))
                            .font(.caption)
                            .foregroundStyle(item.isCompleted ? .green : .secondary)
                    }
                }
                if todayTasks.allSatisfy(\.isCompleted) {
                    Label(ru ? "Все три задания на сегодня выполнены!" : "今天的三项都完成了", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                }
            }

            Section(ru ? "Локальные задания и награды" : "本机任务与里程碑") {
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
                Text(ru ? "Прогресс заданий вычисляется из локального хранилища без сервера." : "任务进度直接从本机收藏、复习与打卡记录实时计算，完成后自动刷新，不涉及积分充值或云端排行。")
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
        localPoints = StudyRecordsEngine.computeLocalPoints(
            checkInDates: dates,
            dailyActivity: StudyRecordsEngine.loadDailyStudyActivity()
        )
    }
}

struct WidgetsPreviewView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var snapshot = WidgetSnapshot(savedCount: 0, dueCount: 0, streakDays: 0, checkedInToday: false, updatedAtISO: "")
    @State private var selectedTheme = StudyRecordsEngine.loadWidgetTheme()
    @State private var copiedNotice = false
    @State private var lastFeatureTitle: String = "" 

    private let themeOptions: [(id: String, titleZh: String, titleRu: String, colors: [Color])] = [
        ("ocean", "海蓝", "Океан", [Color(red: 0.16, green: 0.38, blue: 0.89), Color(red: 0, green: 0.60, blue: 0.64)]),
        ("sunset", "暖橙", "Закат", [Color(red: 0.88, green: 0.36, blue: 0.16), Color(red: 0.95, green: 0.62, blue: 0.22)]),
        ("forest", "松绿", "Лес", [Color(red: 0.12, green: 0.52, blue: 0.38), Color(red: 0.24, green: 0.68, blue: 0.50)]),
        ("indigo", "夜靛", "Индиго", [Color(red: 0.28, green: 0.24, blue: 0.68), Color(red: 0.45, green: 0.34, blue: 0.82)])
    ]

    private var activeGradientColors: [Color] {
        themeOptions.first(where: { $0.id == selectedTheme })?.colors ?? themeOptions[0].colors
    }

    var body: some View {
        let sentence = StudyRecordsEngine.dailySentence()
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill").foregroundStyle(.blue)
                    Text(ru
                         ? "Виджет-карточки работают внутри приложения (без системного Widget Extension). Выбранная тема сохраняется локально."
                         : "当前在 App 内提供每日一句与待复习数卡片（未新建系统 Widget Extension），主题色保存在本机，支持一键复制。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 8) {
                    Text(ru ? "Тема карточек" : "选择卡片主题色")
                        .font(.headline)
                    HStack(spacing: 10) {
                        ForEach(themeOptions, id: \.id) { opt in
                            Button {
                                selectedTheme = opt.id
                                StudyRecordsEngine.saveWidgetTheme(opt.id)
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(LinearGradient(colors: opt.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 14, height: 14)
                                    Text(ru ? opt.titleRu : opt.titleZh)
                                        .font(.caption.weight(.medium))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(selectedTheme == opt.id ? Color("PangyiAccent").opacity(0.18) : Color.secondary.opacity(0.12))
                                )
                                .overlay(
                                    Capsule().stroke(selectedTheme == opt.id ? Color("PangyiAccent") : Color.clear, lineWidth: 1.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(ru ? "Фраза дня" : "每日一句", systemImage: "quote.opening")
                            .font(.caption.bold())
                            .foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        Button {
                            UIPasteboard.general.string = "\(sentence.ru)\n\(sentence.zh)"
                            copiedNotice = true
                        } label: {
                            Label(copiedNotice ? (ru ? "Скопировано" : "已复制") : (ru ? "Копировать" : "复制"), systemImage: copiedNotice ? "checkmark" : "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.22), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Text(sentence.ru)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Text(sentence.zh)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.9))
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(colors: activeGradientColors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 20)
                )

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(ru ? "Pangyi" : "旁译", systemImage: "book.closed.fill")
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
                        LinearGradient(colors: activeGradientColors, startPoint: .topLeading, endPoint: .bottomTrailing),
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
                            Text(ru ? "\(snapshot.streakDays) дн." : "\(snapshot.streakDays) 天").bold().monospacedDigit()
                        }.font(.subheadline)
                        HStack {
                            Text(ru ? "Сегодня" : "今日打卡")
                            Spacer()
                            Text(snapshot.checkedInToday ? "✓" : (ru ? "Нет" : "未打卡")).foregroundStyle(snapshot.checkedInToday ? .green : .secondary)
                        }.font(.subheadline)
                        HStack {
                            Text(ru ? "Недавно" : "最近学习")
                            Spacer()
                            Text(lastFeatureTitle.isEmpty ? (ru ? "Нет" : "暂无") : lastFeatureTitle)
                                .lineLimit(1)
                                .foregroundStyle(.secondary)
                        }.font(.caption)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, minHeight: 130, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(ru ? "Локальный экспорт данных (WidgetSnapshot)" : "本机卡片数据快照")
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
        selectedTheme = StudyRecordsEngine.loadWidgetTheme()
        let dates = StudyRecordsEngine.loadCheckInDates()
        let today = StudyRecordsEngine.dayKey(for: Date())
        let summary = StudyRecordsEngine.computeStatistics(
            items: store.allItems(),
            dueItems: store.dueItems(),
            checkInDates: dates
        )
        snapshot = StudyRecordsEngine.exportWidgetSnapshot(summary: summary, checkedInToday: dates.contains(today))
        if let featureID = StudyRecordsEngine.loadLastOpenedFeature(),
           let feature = LearningFeature.all.first(where: { $0.id == featureID }) {
            lastFeatureTitle = feature.title(ru)
        } else {
            lastFeatureTitle = ""
        }
    }
}
