import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import PangyiCore

private enum ReviewFilterTab: String, CaseIterable, Identifiable {
    case due
    case reviewed
    case upcoming
    case recommended

    var id: String { rawValue }
}

struct ReviewScreen: View {
    let api: APIClient
    let studyRepository: StudyRepository

    @State private var dueItems: [StudyItem] = []
    @State private var allItems: [StudyItem] = []
    @State private var reviewedTodayCount = 0
    @State private var streakDays = 0
    @State private var searchText = ""
    @State private var selectedTab: ReviewFilterTab = .due
    @State private var isAnswerRevealed = false
    @State private var refreshedGloss: String?
    @State private var refreshTask: Task<Void, Never>?
    @State private var refreshError: LocalizedStringKey?
    @State private var confirmsRefresh = false
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var proManager: ProMembershipManager
    @EnvironmentObject private var accountSession: AccountSessionObservable
    @State private var lastRatedSummary: String?
    @State private var showingWordBooks = false
    @State private var showingFlashBlitz = false
    @State private var showingExportSheet = false
    @State private var sourceArticleToOpen: String? = nil
    @StateObject private var readingSession = ReadingSession()
    @StateObject private var speech = SpeechPlayer()
    @StateObject private var wordBookSession = WordBooksSession()

    private var ru: Bool {
        locale.language.languageCode?.identifier == "ru"
    }

    private var snapshot: ReviewDashboardSnapshot {
        EbbinghausReviewEngine.buildSnapshot(
            allItems: allItems,
            dueItems: dueItems,
            reviewedTodayCount: reviewedTodayCount,
            streakDays: streakDays,
            dailyGoalCount: AppPreferencesStore.load().dailyReviewGoal
        )
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if let lastRatedSummary {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                        Text(lastRatedSummary)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.green.opacity(colorScheme == .dark ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                // 1. Ebbinghaus Forgetting Curve Cockpit
                ebbinghausHeroCard

                // 2. 2x2 Interactive Status Cards (Due / Reviewed / Upcoming / Recommended)
                statusGridSection

                // 3. 60s Flash Blitz Mini-Game Banner
                flashBlitzBanner

                // 4. Active Review Flashcard OR Zero-Empty Starter Decks
                if let currentCard = dueItems.first {
                    activeFlashcardSection(currentCard)
                } else {
                    emptyOrDoneSection
                }

                // 5. Filtered Study Items List
                filteredListSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground))
        .accessibilityIdentifier("review.screen")
        .navigationTitle("tab.review")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingExportSheet = true
                } label: {
                    Label(ru ? "Экспорт" : "导出", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("review.exportButton")
            }
        }
        .sheet(isPresented: $showingWordBooks, onDismiss: reload) {
            NavigationStack {
                WordBookCourse(
                    api: api,
                    ru: ru,
                    store: studyRepository,
                    session: wordBookSession
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(ru ? "Закрыть" : "关闭") {
                            showingWordBooks = false
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showingFlashBlitz, onDismiss: reload) {
            ReviewFlashBlitzSheet(ru: ru, items: allItems, speech: speech)
        }
        .sheet(isPresented: $showingExportSheet) {
            VocabExportSheet(items: allItems, ru: ru)
                .environmentObject(proManager)
                .environmentObject(accountSession)
        }
        .searchable(text: $searchText, prompt: Text("study.search"))
        .onAppear(perform: reload)
        .onDisappear {
            refreshTask?.cancel()
            refreshTask = nil
            speech.stop()
        }
    }

    // MARK: - 1. Ebbinghaus Cockpit Card

    private var ebbinghausHeroCard: some View {
        let snap = snapshot
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color("PangyiAccent"))
                        Text(ru ? "Кривая Эббингауза · 7 точек" : "艾宾浩斯 7 节点记忆驾驶舱")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(snap.retentionPercent)%")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                        Text(ru ? "индекс памяти" : "预计记忆保持率")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(ru ? snap.activeStageLabelRu : snap.activeStageLabelZh)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(0.10), lineWidth: 6)
                        .frame(width: 58, height: 58)
                    Circle()
                        .trim(from: 0, to: max(0.05, snap.dailyGoalProgress))
                        .stroke(
                            AngularGradient(
                                colors: [Color("PangyiAccent"), .green, Color("PangyiAccent")],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 58, height: 58)
                    VStack(spacing: 0) {
                        Text("\(snap.reviewedTodayCount)/\(snap.dailyGoalCount)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                        Text(ru ? "цель" : "今日")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Dual-curve Ebbinghaus Canvas
            EbbinghausCurveView(ru: ru)

            let rank = EbbinghausReviewEngine.memoryRank(masteredCount: snap.masteredCount, streakDays: snap.streakDays)
            HStack(spacing: 10) {
                Label(
                    ru ? rank.titleRu : rank.titleZh,
                    systemImage: rank.iconName
                )
                .font(.caption2.weight(.bold))
                .foregroundStyle(.purple)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.purple.opacity(colorScheme == .dark ? 0.22 : 0.12), in: Capsule())

                Label(
                    ru ? "\(snap.streakDays) дн." : "连签 \(snap.streakDays) 天",
                    systemImage: "flame.fill"
                )
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.orange)
                Spacer()
                Text(
                    ru
                        ? "Освоено: \(snap.masteredCount) · Цель: \(snap.dailyGoalCount)"
                        : "已掌握 \(snap.masteredCount) 条 · 每日目标 \(snap.dailyGoalCount)"
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("review.loopSummary")
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06), lineWidth: 0.8)
        )
    }

    // MARK: - 2. 2x2 Interactive Status Cards

    private var statusGridSection: some View {
        let snap = snapshot
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            statusCard(
                tab: .due,
                title: ru ? "К повторению" : "待复习",
                value: "\(snap.dueCount)",
                subtitle: ru ? "Пора закрепить" : "到达遗忘临界点",
                icon: "clock.badge.exclamationmark.fill",
                tint: .orange
            )
            statusCard(
                tab: .reviewed,
                title: ru ? "Уже повторено" : "已经复习",
                value: "\(snap.reviewedTodayCount)",
                subtitle: ru ? "Освоено \(snap.masteredCount)" : "长期掌握 \(snap.masteredCount) 词",
                icon: "checkmark.circle.fill",
                tint: .green
            )
            statusCard(
                tab: .upcoming,
                title: ru ? "Ещё в очереди" : "还未复习",
                value: "\(snap.upcomingCount)",
                subtitle: ru ? "По графику позже" : "按曲线排队巩固",
                icon: "hourglass.circle.fill",
                tint: .blue
            )
            statusCard(
                tab: .recommended,
                title: ru ? "Рекомендуем" : "推荐复习",
                value: "\(snap.recommendedCount)",
                subtitle: ru ? "Высокий риск забыть" : "智能抗遗忘精选",
                icon: "sparkles",
                tint: .purple
            )
        }
    }

    private func statusCard(
        tab: ReviewFilterTab,
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        tint: Color
    ) -> some View {
        let selected = selectedTab == tab
        return Button {
            triggerSelectionHaptic()
            withAnimation(.snappy(duration: 0.2)) {
                selectedTab = tab
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                    Spacer()
                    Text(value)
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                selected
                    ? tint.opacity(colorScheme == .dark ? 0.22 : 0.12)
                    : Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 15, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(
                        selected ? tint.opacity(0.75) : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                        lineWidth: selected ? 1.4 : 0.7
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3. 60s Flash Blitz Mini-Game Banner

    private var flashBlitzBanner: some View {
        Button {
            triggerLightHaptic()
            showingFlashBlitz = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 40, height: 40)
                    Image(systemName: "bolt.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(ru ? "Блиц-тренировка 60 сек" : "⚡ 60 秒极速闪击战 · 连击刷分")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Text(ru ? "Слушай и выбирай перевод на скорость · без пустых экранов" : "听俄语/看重音极速四选一 · 碎片时间也能狂刷记忆")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "play.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(8)
                    .background(Color.white.opacity(0.22), in: Circle())
            }
            .padding(13)
            .background(
                LinearGradient(
                    colors: [Color.purple, Color.indigo, Color("PangyiAccent")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .shadow(color: Color.purple.opacity(colorScheme == .dark ? 0.32 : 0.16), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4A. Active Flashcard (4-Grade Ebbinghaus)

    private func activeFlashcardSection(_ currentCard: StudyItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    currentCard.kind == .word ? (ru ? "Слово" : "艾宾浩斯词卡") : (ru ? "Фраза" : "艾宾浩斯句卡"),
                    systemImage: "rectangle.stack.fill"
                )
                .font(.caption.weight(.bold))
                .foregroundStyle(Color("PangyiAccent"))
                Spacer()
                Text(ru ? "Осталось \(dueItems.count)" : "剩余 \(dueItems.count) 张")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Button {
                    triggerLightHaptic()
                    _ = speech.play(currentCard.russianText, rateMultiplier: 0.70)
                } label: {
                    Text("0.7×")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color("PangyiAccent"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ru ? "Медленно" : "慢速朗读")

                Button {
                    triggerLightHaptic()
                    _ = speech.play(currentCard.russianText)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color("PangyiAccent"), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("speech.play")
            }

            StressedRussianText(currentCard.stressedText ?? currentCard.russianText)
                .font(.title2.weight(.bold))
                .textSelection(.enabled)

            if let context = currentCard.contextSentence, !context.isEmpty {
                Text(context)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let articleID = currentCard.sourceArticleID, !articleID.isEmpty, !articleID.hasPrefix("film:") {
                HStack(spacing: 8) {
                    Text((ru ? "Источник: " : "来源文章：") + (currentCard.sourceArticleTitle ?? articleID))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        sourceArticleToOpen = articleID
                    } label: {
                        Label(ru ? "Открыть" : "打开原文", systemImage: "doc.text")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                }
            }

            if isAnswerRevealed {
                Divider()
                if let lemma = currentCard.lemma, lemma != currentCard.russianText {
                    Text(lemma)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(refreshedGloss ?? currentCard.chineseMeaning)
                    .font(.headline)
                    .textSelection(.enabled)

                if api.isConfigured, currentCard.kind == .word {
                    Button {
                        confirmsRefresh = true
                    } label: {
                        if refreshTask != nil {
                            ProgressView()
                        } else {
                            Label("study.refresh.online", systemImage: "arrow.clockwise")
                                .font(.footnote)
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(refreshTask != nil)
                    .confirmationDialog("privacy.send", isPresented: $confirmsRefresh, titleVisibility: .visible) {
                        Button("study.refresh.online") {
                            refreshTask = Task { await refreshOnlineMeaning(for: currentCard) }
                        }
                    } message: {
                        Text("privacy.explanation")
                    }
                    if let refreshError {
                        Text(refreshError).foregroundStyle(.secondary)
                    }
                }

                // 4-Grade Ebbinghaus Rating Row
                HStack(spacing: 8) {
                    gradeButton(.again, tint: .red)
                    gradeButton(.hard, tint: .orange)
                    gradeButton(.good, tint: .green)
                    gradeButton(.easy, tint: .blue)
                }
                .padding(.top, 4)
            } else {
                Button {
                    triggerLightHaptic()
                    withAnimation(.snappy(duration: 0.22)) {
                        isAnswerRevealed = true
                    }
                    if AppPreferencesStore.load().autoSpeakOnFlip {
                        _ = speech.play(currentCard.russianText)
                    }
                } label: {
                    Text("review.reveal")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color("PangyiAccent").opacity(0.35), lineWidth: 1)
        )
    }

    private func gradeButton(_ grade: EbbinghausGrade, tint: Color) -> some View {
        Button {
            rateCurrent(grade: grade)
        } label: {
            VStack(spacing: 2) {
                Text(ru ? grade.titleRu : grade.titleZh)
                    .font(.caption.weight(.bold))
                Text(grade.hintZh)
                    .font(.system(size: 10))
                    .opacity(0.85)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(tint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4B. Starter Decks & Zero-Empty Action Card

    private var emptyOrDoneSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(allItems.isEmpty
                             ? (ru ? "Нет карточек" : "暂无复习卡片")
                             : (ru ? "На сегодня всё повторено!" : "今日到期卡片已清零！"))
                            .font(.headline)
                        if allItems.isEmpty {
                            Text(ru ? "Быстрый старт" : "一键开刷")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color("PangyiAccent"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                        }
                    }
                    Text(allItems.isEmpty
                         ? (ru ? "Добавьте готовую подборку в очередь Эббингауза одним нажатием." : "挑一组高频词包一键加入艾宾浩斯队列，立刻开启科学记忆。")
                         : (ru ? "Можно закрепить дополнительный набор или перейти к словарям." : "可以顺手导入一组新词加练，或去词书学新词。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: allItems.isEmpty ? "wand.and.stars" : "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(allItems.isEmpty ? Color("PangyiAccent") : .green)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(EbbinghausReviewEngine.starterDecks) { deck in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: deck.iconName)
                                    .foregroundStyle(Color("PangyiAccent"))
                                Spacer()
                                Text(ru ? "\(deck.items.count) сл." : "\(deck.items.count) 词")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                            }
                            Text(ru ? deck.titleRu : deck.titleZh)
                                .font(.subheadline.weight(.bold))
                            Text(deck.subtitleZh)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            Button {
                                importStarterDeck(deck)
                            } label: {
                                Label(ru ? "Добавить" : "一键加入复习", systemImage: "plus.circle.fill")
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .padding(12)
                        .frame(width: 172)
                        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }

            Button {
                showingWordBooks = true
            } label: {
                Label(
                    ru ? "Открыть словари" : "去词书学新词",
                    systemImage: "books.vertical.fill"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("review.openWordBooks")
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06), lineWidth: 0.8)
        )
    }

    // MARK: - 5. Filtered Study Items List

    private var displayedItems: [StudyItem] {
        let base: [StudyItem]
        let dueIDs = Set(dueItems.map(\.id))
        switch selectedTab {
        case .due:
            base = dueItems.isEmpty ? allItems : dueItems
        case .reviewed:
            base = allItems.filter { $0.reviewState.streak >= 1 }
        case .upcoming:
            base = allItems.filter { !dueIDs.contains($0.id) && $0.reviewState.streak < 3 }
        case .recommended:
            base = EbbinghausReviewEngine.recommendedItems(from: allItems, dueItems: dueItems)
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return base }
        return base.filter {
            $0.russianText.lowercased().contains(q)
                || ($0.lemma?.lowercased().contains(q) ?? false)
                || $0.chineseMeaning.lowercased().contains(q)
        }
    }

    private var sectionHeaderTitle: String {
        switch selectedTab {
        case .due: return ru ? "Список к повторению" : "待复习与收藏词句"
        case .reviewed: return ru ? "Уже повторено и освоено" : "已复习与长期巩固"
        case .upcoming: return ru ? "В очереди по графику" : "还未到期（排队巩固）"
        case .recommended: return ru ? "Рекомендуем повторить сейчас" : "智能推荐复习清单"
        }
    }

    private var filteredListSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(sectionHeaderTitle)
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("\(displayedItems.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)

            if displayedItems.isEmpty {
                Text(ru ? "В этой категории пока пусто." : "当前分类暂无词条，可切换上方卡片或一键导入推荐词包。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                ForEach(displayedItems) { item in
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                StressedRussianText(item.stressedText ?? item.russianText)
                                    .font(.headline)
                                Spacer()
                                memoryDots(streak: item.reviewState.streak)
                            }
                            Text(item.chineseMeaning)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Button {
                            triggerLightHaptic()
                            _ = speech.play(item.russianText)
                        } label: {
                            Image(systemName: "speaker.wave.2")
                                .font(.subheadline)
                                .foregroundStyle(Color("PangyiAccent"))
                                .frame(width: 34, height: 34)
                                .background(Color("PangyiAccent").opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contextMenu {
                        if allItems.contains(where: { $0.id == item.id }) {
                            Button(role: .destructive) {
                                studyRepository.removeItems(ids: [item.id])
                                reload()
                            } label: {
                                Label(ru ? "Удалить" : "移除该词条", systemImage: "trash")
                            }
                        } else {
                            Button {
                                studyRepository.upsertFavorite(item)
                                reload()
                            } label: {
                                Label(ru ? "Добавить в повторение" : "加入复习队列", systemImage: "plus.circle")
                            }
                        }
                    }
                }
            }
        }
    }

    private func memoryDots(streak: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<4, id: \.self) { idx in
                Circle()
                    .fill(idx < min(4, streak) ? Color.green : Color.primary.opacity(0.14))
                    .frame(width: 6, height: 6)
            }
        }
    }

    // MARK: - Actions

    private func importStarterDeck(_ deck: StarterReviewDeck) {
        triggerSuccessHaptic()
        for item in deck.items {
            studyRepository.upsertFavorite(item)
        }
        lastRatedSummary = ru
            ? "Добавлено \(deck.items.count) карточек: \(deck.titleRu)"
            : "已将「\(deck.titleZh)」\(deck.items.count) 个精选词条加入今日复习！"
        selectedTab = .due
        reload()
    }

    private func reload() {
        refreshTask?.cancel()
        refreshTask = nil
        refreshError = nil
        dueItems = studyRepository.dueItems()
        allItems = studyRepository.allItems()
        let todayKey = StudyRecordsEngine.dayKey(for: Date())
        let dailyMap = StudyRecordsEngine.loadDailyStudyActivity()
        reviewedTodayCount = dailyMap[todayKey] ?? 0
        streakDays = StudyRecordsEngine.currentStreak(dates: StudyRecordsEngine.loadCheckInDates())
        isAnswerRevealed = false
        refreshedGloss = nil
    }

    private func rateCurrent(grade: EbbinghausGrade) {
        let remembered = (grade != .again)
        if remembered {
            triggerSuccessHaptic()
        } else {
            triggerLightHaptic()
        }
        guard let current = dueItems.first else { return }
        speech.stop()
        let now = Date()
        let nextState = current.reviewState.rated(remembered: remembered, at: now)
        let dueDay = StudyRecordsEngine.dayKey(for: nextState.dueAt)
        lastRatedSummary = "「\(current.stressedText ?? current.russianText)」已标记为「\(grade.titleZh)」，下次复习：\(dueDay)"
        studyRepository.recordReview(id: current.id, remembered: remembered, at: now)
        if grade == .easy {
            // Bonus step for instant mastery ("秒杀")
            studyRepository.recordReview(id: current.id, remembered: true, at: now)
        }
        StudyRecordsEngine.recordDailyStudyActivity(count: 1, date: now)
        StudyRecordsEngine.markReviewedToday(today: now)
        reload()
    }

    private func triggerSuccessHaptic() {
        #if canImport(UIKit)
        guard AppPreferencesStore.load().hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    private func triggerLightHaptic() {
        #if canImport(UIKit)
        guard AppPreferencesStore.load().hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    private func triggerSelectionHaptic() {
        #if canImport(UIKit)
        guard AppPreferencesStore.load().hapticsEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    @MainActor
    private func refreshOnlineMeaning(for item: StudyItem) async {
        defer { if !Task.isCancelled { refreshTask = nil } }
        guard api.isConfigured, !Task.isCancelled else { return }
        refreshError = nil
        do {
            let entries = try await DictionaryService(api: api).lookup(item.russianText)
            try Task.checkCancellation()
            let match = entries.first { $0.lemma == item.lemma && $0.stress == item.stressedText }
                ?? entries.first { $0.lemma == item.lemma }
            if let match {
                refreshedGloss = match.gloss
            } else {
                refreshError = "dictionary.empty"
            }
        } catch {
            if !Task.isCancelled { refreshError = error.messageKey }
        }
    }
}

// MARK: - Ebbinghaus Dual-Curve Visualization

private struct EbbinghausCurveView: View {
    let ru: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 6) {
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let padX: CGFloat = 6
                let padY: CGFloat = 8
                let usableW = max(1, w - padX * 2)
                let usableH = max(1, h - padY * 2)

                func point(index: Int, total: Int, value: Double) -> CGPoint {
                    let x = padX + usableW * CGFloat(index) / CGFloat(max(1, total - 1))
                    let y = padY + usableH * CGFloat(1.0 - value)
                    return CGPoint(x: x, y: y)
                }

                // Subtle horizontal grid lines
                for level in [0.25, 0.5, 0.75] {
                    var grid = Path()
                    let y = padY + usableH * CGFloat(1.0 - level)
                    grid.move(to: CGPoint(x: padX, y: y))
                    grid.addLine(to: CGPoint(x: w - padX, y: y))
                    context.stroke(grid, with: .color(.secondary.opacity(0.18)), style: StrokeStyle(lineWidth: 0.7, dash: [3, 3]))
                }

                // Forgetting curve without review (red dashed)
                let forget = EbbinghausReviewEngine.forgettingCurveWithoutReview
                var forgetPath = Path()
                for (i, v) in forget.enumerated() {
                    let pt = point(index: i, total: forget.count, value: v)
                    if i == 0 { forgetPath.move(to: pt) } else { forgetPath.addLine(to: pt) }
                }
                context.stroke(forgetPath, with: .color(.red.opacity(0.65)), style: StrokeStyle(lineWidth: 1.8, dash: [4, 4]))

                // Reinforced retention curve with Pangyi (green/accent solid + dots)
                let keep = EbbinghausReviewEngine.retentionCurveWithReview
                var keepPath = Path()
                for (i, v) in keep.enumerated() {
                    let pt = point(index: i, total: keep.count, value: v)
                    if i == 0 { keepPath.move(to: pt) } else { keepPath.addLine(to: pt) }
                }
                context.stroke(keepPath, with: .color(.green), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))

                for (i, v) in keep.enumerated() {
                    let pt = point(index: i, total: keep.count, value: v)
                    let rect = CGRect(x: pt.x - 3, y: pt.y - 3, width: 6, height: 6)
                    context.fill(Path(ellipseIn: rect), with: .color(.green))
                }
            }
            .frame(height: 68)
            .padding(.horizontal, 4)
            .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack {
                ForEach(ru ? EbbinghausReviewEngine.checkpointLabelsRu : EbbinghausReviewEngine.checkpointLabelsZh, id: \.self) { label in
                    Text(label)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                    Text(ru ? "С повторением Pangyi (~90%)" : "按旁译曲线复习（稳守 ~90%）")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 4) {
                    Circle().fill(Color.red.opacity(0.7)).frame(width: 7, height: 7)
                    Text(ru ? "Без повторения (~20%)" : "不复习自然遗忘（跌至 ~20%）")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
    }
}

// MARK: - 60s Flash Blitz Mini-Game Sheet

private struct ReviewFlashBlitzSheet: View {
    let ru: Bool
    let items: [StudyItem]
    @ObservedObject var speech: SpeechPlayer

    @Environment(\.dismiss) private var dismiss
    @State private var questions: [FlashBlitzQuestion] = []
    @State private var currentIndex = 0
    @State private var score = 0
    @State private var combo = 0
    @State private var maxCombo = 0
    @State private var secondsLeft = 60
    @State private var isFinished = false
    @State private var feedbackCorrect: Bool? = nil
    @State private var timer: Timer?

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                // Top HUD
                HStack {
                    Label("\(secondsLeft)s", systemImage: "timer")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(secondsLeft <= 10 ? .red : Color("PangyiAccent"))
                    Spacer()
                    Label("Combo ×\(combo)", systemImage: "flame.fill")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.orange)
                    Spacer()
                    Text(ru ? "Счёт: \(score)" : "得分 \(score)")
                        .font(.headline.monospacedDigit())
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)

                ProgressView(value: Double(secondsLeft), total: 60)
                    .tint(secondsLeft <= 10 ? .red : Color("PangyiAccent"))
                    .padding(.horizontal, 16)

                if isFinished || questions.isEmpty {
                    Spacer()
                    VStack(spacing: 14) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 52))
                            .foregroundStyle(.orange)
                        Text(ru ? "Блиц завершён!" : "60 秒闪击战结束！")
                            .font(.title2.weight(.bold))
                        Text(ru ? "Итоговый счёт: \(score) · Макс. комбо: ×\(maxCombo)" : "本局得分：\(score) 分 · 最高连击：×\(maxCombo)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button {
                            startGame()
                        } label: {
                            Label(ru ? "Сыграть ещё раз" : "再来一局", systemImage: "arrow.clockwise")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.horizontal, 28)
                    }
                    Spacer()
                } else {
                    let q = questions[currentIndex]
                    Spacer()
                    VStack(spacing: 12) {
                        Button {
                            _ = speech.play(q.promptRussian)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "speaker.wave.2.fill")
                                StressedRussianText(q.promptStressed)
                                    .font(.title.weight(.bold))
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 14)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        if let feedbackCorrect {
                            Text(feedbackCorrect ? (ru ? "Точно! +10" : "秒杀！+10") : (ru ? "Мимо · \(q.correctOption)" : "正确答案：\(q.correctOption)"))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(feedbackCorrect ? .green : .red)
                        }
                    }

                    VStack(spacing: 10) {
                        ForEach(q.options, id: \.self) { opt in
                            Button {
                                handleAnswer(opt, for: q)
                            } label: {
                                Text(opt)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    Spacer()
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(ru ? "Блиц 60с" : "60 秒极速闪击战")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ru ? "Готово" : "结束") {
                        stopTimer()
                        speech.stop()
                        dismiss()
                    }
                }
            }
            .onAppear(perform: startGame)
            .onDisappear {
                stopTimer()
                speech.stop()
            }
        }
    }

    private func startGame() {
        stopTimer()
        questions = EbbinghausReviewEngine.buildBlitzQuestions(from: items, count: 24)
        currentIndex = 0
        score = 0
        combo = 0
        maxCombo = 0
        secondsLeft = 60
        isFinished = false
        feedbackCorrect = nil
        if let first = questions.first {
            _ = speech.play(first.promptRussian)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            Task { @MainActor in
                if secondsLeft > 1 {
                    secondsLeft -= 1
                } else {
                    secondsLeft = 0
                    isFinished = true
                    stopTimer()
                }
            }
        }
    }

    private func handleAnswer(_ choice: String, for question: FlashBlitzQuestion) {
        let correct = (choice == question.correctOption)
        feedbackCorrect = correct
        #if canImport(UIKit)
        if AppPreferencesStore.load().hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(correct ? .success : .warning)
        }
        #endif
        if correct {
            combo += 1
            maxCombo = max(maxCombo, combo)
            score += 10 + min(20, combo * 2)
        } else {
            combo = 0
        }
        if currentIndex + 1 < questions.count {
            currentIndex += 1
            _ = speech.play(questions[currentIndex].promptRussian)
        } else {
            isFinished = true
            stopTimer()
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}

private struct VocabExportSheet: View {
    let items: [StudyItem]
    let ru: Bool
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var proManager: ProMembershipManager
    @EnvironmentObject private var accountSession: AccountSessionObservable

    @State private var format: VocabExportFormatter.Format = .ankiTSV
    @State private var copiedBanner = false
    @State private var showingProPaywall = false

    private var exportResult: VocabExportFormatter.ExportResult {
        VocabExportFormatter.export(items: items, format: format, isPro: proManager.isPro)
    }

    var body: some View {
        NavigationStack {
            List {
                if items.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(
                                ru ? "Словарь пока пуст" : "生词本暂无词条",
                                systemImage: "tray"
                            )
                            .font(.headline)
                            Text(
                                ru
                                    ? "Сохраняйте слова из словаря или чтения, чтобы экспортировать их в Anki (.tsv) или таблицу (.csv)."
                                    : "在查词、阅读或翻译中点击收藏加入生词本后，即可一键导出至 Anki（.tsv）或 Excel/Numbers 表格（.csv）。"
                            )
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                } else {
                    Section(ru ? "Формат экспорта" : "选择导出格式") {
                        Picker(ru ? "Формат" : "格式", selection: $format) {
                            Text(ru ? "Anki карточки (.tsv)" : "Anki 记忆卡片 (.tsv)")
                                .tag(VocabExportFormatter.Format.ankiTSV)
                            Text(ru ? "Таблица CSV (.csv)" : "Excel / 表格 (.csv)")
                                .tag(VocabExportFormatter.Format.csv)
                        }
                        .pickerStyle(.segmented)

                        HStack {
                            Text(ru ? "Будет экспортировано" : "本次导出词条数")
                            Spacer()
                            Text("\(exportResult.exportedCount) / \(exportResult.totalCount)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(exportResult.wasTruncatedForFree ? .orange : Color("PangyiAccent"))
                        }
                    }

                    if exportResult.wasTruncatedForFree {
                        Section {
                            VStack(alignment: .leading, spacing: 8) {
                                Label(
                                    ru ? "Бесплатный предпросмотр: до \(VocabExportFormatter.freeExportLimit) слов" : "免费版支持试导出前 \(VocabExportFormatter.freeExportLimit) 条",
                                    systemImage: "crown.fill"
                                )
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.orange)
                                Text(
                                    ru
                                        ? "Откройте Pangyi Pro, чтобы экспортировать все \(exportResult.totalCount) слов без ограничений."
                                        : "升级旁译 Pro 即可无上限一键导出全部 \(exportResult.totalCount) 条生词与例句。"
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                Button {
                                    showingProPaywall = true
                                } label: {
                                    Label(ru ? "Открыть Pangyi Pro" : "升级旁译 Pro 解锁全量导出", systemImage: "sparkles")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .padding(.vertical, 4)
                        }
                    }

                    Section(ru ? "Действия" : "导出与分享") {
                        ShareLink(
                            item: exportResult.content,
                            subject: Text(ru ? "Словарь Pangyi (\(exportResult.suggestedFilename))" : "旁译生词本导出（\(exportResult.suggestedFilename)）")
                        ) {
                            Label(
                                ru ? "Поделиться / Сохранить (\(exportResult.suggestedFilename))" : "分享 / 存入文件（\(exportResult.suggestedFilename)）",
                                systemImage: "square.and.arrow.up"
                            )
                            .font(.subheadline.weight(.semibold))
                        }

                        Button {
                            #if canImport(UIKit)
                            UIPasteboard.general.string = exportResult.content
                            #endif
                            copiedBanner = true
                        } label: {
                            Label(
                                copiedBanner
                                    ? (ru ? "Скопировано в буфер обмена" : "已复制全部导出内容到剪贴板")
                                    : (ru ? "Скопировать текст экспорта" : "复制导出文本到剪贴板"),
                                systemImage: copiedBanner ? "checkmark.circle.fill" : "doc.on.doc"
                            )
                        }
                    }
                }
            }
            .navigationTitle(ru ? "Экспорт словаря" : "生词本导出（Anki / CSV）")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingProPaywall) {
                PangyiProPaywallView(ru: ru)
                    .environmentObject(proManager)
                    .environmentObject(accountSession)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Готово" : "完成") {
                        dismiss()
                    }
                }
            }
        }
    }
}

