import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import PangyiCore

struct ReviewScreen: View {
    let api: APIClient
    let studyRepository: StudyRepository

    @State private var dueItems: [StudyItem] = []
    @State private var allItems: [StudyItem] = []
    @State private var searchText = ""
    @State private var isAnswerRevealed = false
    @State private var refreshedGloss: String?
    @State private var refreshTask: Task<Void, Never>?
    @State private var refreshError: LocalizedStringKey?
    @State private var confirmsRefresh = false
    @Environment(\.locale) private var locale
    @State private var lastRatedSummary: String?
    @State private var showingWordBooks = false
    @State private var sourceArticleToOpen: String? = nil
    @StateObject private var readingSession = ReadingSession()
    @StateObject private var speech = SpeechPlayer()
    @StateObject private var wordBookSession = WordBooksSession()

    var body: some View {
        List {
            if let lastRatedSummary {
                Section {
                    Label(lastRatedSummary, systemImage: "calendar.badge.checkmark")
                        .font(.footnote)
                        .foregroundStyle(.green)
                }
            }

            if let currentCard = dueItems.first {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(currentCard.kind == .word ? "study.kind.word" : "study.kind.sentence")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(dueItems.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Button {
                                _ = speech.play(currentCard.russianText)
                            } label: {
                                Image(systemName: "speaker.wave.2")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("speech.play")
                        }

                        Text(currentCard.stressedText ?? currentCard.russianText)
                            .font(.title3.weight(.semibold))
                            .textSelection(.enabled)

                        if let context = currentCard.contextSentence, !context.isEmpty {
                            Text(context)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        if let articleID = currentCard.sourceArticleID, !articleID.isEmpty, !articleID.hasPrefix("film:") {
                            HStack(spacing: 8) {
                                Text((locale.language.languageCode?.identifier == "ru" ? "Источник: " : "来源文章：") + (currentCard.sourceArticleTitle ?? articleID))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    sourceArticleToOpen = articleID
                                } label: {
                                    Label(locale.language.languageCode?.identifier == "ru" ? "Открыть статью" : "打开原文", systemImage: "doc.text")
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
                                .font(.body)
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

                            HStack(spacing: 12) {
                                Button(role: .destructive) {
                                    rateCurrent(remembered: false)
                                } label: {
                                    Text("review.again")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)

                                Button {
                                    rateCurrent(remembered: true)
                                } label: {
                                    Text("review.remembered")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .padding(.top, 4)
                        } else {
                            Button {
                                isAnswerRevealed = true
                            } label: {
                                Text("review.reveal")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("review.today")
                }
            } else {
                Section {
                    VStack(spacing: 12) {
                        let mastered = allItems.filter { $0.reviewState.streak >= 3 }.count
                        let mistakes = VocabDrillsProgressStore.load().wrongWordIDs.count
                        let loop = StudyLoopEngine.buildClosingSummary(
                            dueCount: 0,
                            mistakeCount: mistakes,
                            masteredCount: mastered,
                            dailyGoalCount: StudyPlanGoalStore.loadGoal(),
                            totalSavedCount: allItems.count
                        )
                        Text(locale.language.languageCode?.identifier == "ru" ? "На сегодня к повторению: 0" : "今日到期卡片：0 张")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(
                            locale.language.languageCode?.identifier == "ru"
                                ? "Освоено: \(loop.masteredCount) · Ошибки: \(loop.mistakeCount) · Цель: \(loop.dailyGoalCount)"
                                : "已掌握 \(loop.masteredCount) 条 · 待回练错题 \(loop.mistakeCount) 条 · 每日目标 \(loop.dailyGoalCount)"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("review.loopSummary")
                        ContentUnavailableView(
                            allItems.isEmpty ? "review.empty.title" : "review.done.title",
                            systemImage: allItems.isEmpty ? "bookmark" : "checkmark.circle",
                            description: Text(allItems.isEmpty ? "review.empty.description" : "review.done.description")
                        )
                        Button {
                            showingWordBooks = true
                        } label: {
                            Label(
                                locale.language.languageCode?.identifier == "ru" ? "Открыть словари" : "去词书学新词",
                                systemImage: "books.vertical.fill"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("review.openWordBooks")
                    }
                    .padding(.vertical, 6)
                }
            }

            if !filteredItems.isEmpty {
                Section("study.saved.list") {
                    ForEach(filteredItems) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.stressedText ?? item.russianText)
                                    .font(.headline)
                                Spacer()
                                Text(item.kind == .word ? "study.kind.word" : "study.kind.sentence")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Text(item.chineseMeaning)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if let context = item.contextSentence, !context.isEmpty {
                                Text(context)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete(perform: deleteItems)
                }
            }
        }
        .accessibilityIdentifier("review.screen")
        .navigationTitle("tab.review")
        .sheet(isPresented: $showingWordBooks, onDismiss: reload) {
            NavigationStack {
                WordBookCourse(
                    api: api,
                    ru: locale.language.languageCode?.identifier == "ru",
                    store: studyRepository,
                    session: wordBookSession
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(locale.language.languageCode?.identifier == "ru" ? "Закрыть" : "关闭") {
                            showingWordBooks = false
                        }
                    }
                }
            }
        }
        .searchable(text: $searchText, prompt: Text("study.search"))
        .onAppear(perform: reload)
        .onDisappear {
            refreshTask?.cancel()
            refreshTask = nil
            speech.stop()
        }
    }

    private var filteredItems: [StudyItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return allItems }
        return allItems.filter {
            $0.russianText.lowercased().contains(q)
                || ($0.lemma?.lowercased().contains(q) ?? false)
                || $0.chineseMeaning.lowercased().contains(q)
        }
    }

    private func reload() {
        refreshTask?.cancel()
        refreshTask = nil
        refreshError = nil
        dueItems = studyRepository.dueItems()
        allItems = studyRepository.allItems()
        isAnswerRevealed = false
        refreshedGloss = nil
    }

    private func rateCurrent(remembered: Bool) {
        #if canImport(UIKit)
        if remembered {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        #endif
        guard let current = dueItems.first else { return }
        speech.stop()
        let now = Date()
        let nextState = current.reviewState.rated(remembered: remembered, at: now)
        let dueDay = StudyRecordsEngine.dayKey(for: nextState.dueAt)
        lastRatedSummary = "「\(current.stressedText ?? current.russianText)」已记录（\(remembered ? "记住" : "忘记")），下次到期：\(dueDay)"
        studyRepository.recordReview(id: current.id, remembered: remembered, at: now)
        StudyRecordsEngine.recordDailyStudyActivity(count: 1, date: now)
        StudyRecordsEngine.markReviewedToday(today: now)
        reload()
    }

    private func deleteItems(at offsets: IndexSet) {
        let idsToDelete = Set(offsets.map { filteredItems[$0].id })
        studyRepository.removeItems(ids: idsToDelete)
        reload()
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
