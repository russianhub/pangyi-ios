import SwiftUI
import PangyiCore

struct StudyHome: View {
    let store: StudyRepository
    let openTab: (String) -> Void
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme

    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase
    @State private var saved = 0
    @State private var due = 0
    @State private var lastFeatureID: String? = StudyRecordsEngine.loadLastOpenedFeature()

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var large: Bool { size.isAccessibilitySize }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: large ? 1 : (ru || size > .xLarge ? 2 : 4))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                challenge
                continueCard
                practice
                notebook
                advancedPractice
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background {
            let base = Color(uiColor: .systemGroupedBackground)
            ZStack(alignment: .top) {
                base
                LinearGradient(colors: [Color(red: 0.16, green: 0.38, blue: 0.89),
                                        Color(red: 0, green: 0.60, blue: 0.64)],
                               startPoint: .leading, endPoint: .trailing)
                    .overlay(LinearGradient(stops: [.init(color: .clear, location: 0.58),
                                                   .init(color: base, location: 1)],
                                            startPoint: .top, endPoint: .bottom))
                    .frame(height: large ? 840 : (ru || size > .xLarge ? 560 : 430))
            }.ignoresSafeArea()
        }
        .navigationTitle(ru ? "Главная" : "旁译")
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: refresh)
        .onChange(of: phase) { if phase == .active { refresh() } }
    }

    private func refresh() {
        saved = store.allItems().count
        due = store.dueItems().count
        lastFeatureID = StudyRecordsEngine.loadLastOpenedFeature()
    }

    private var header: some View {
        VStack(spacing: 18) {
            Button { openTab("dictionary") } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").fontWeight(.semibold)
                    Text(ru ? "Поиск по словарю" : "查单词，输入俄语或中文")
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.right").font(.subheadline)
                }
                .foregroundStyle(colorScheme == .dark ? Color.primary : Color(red: 0.22, green: 0.32, blue: 0.47))
                .padding(.horizontal, 16).padding(.vertical, 13)
                .background(
                    colorScheme == .dark
                        ? Color(uiColor: .secondarySystemGroupedBackground).opacity(0.95)
                        : Color.white.opacity(0.96),
                    in: RoundedRectangle(cornerRadius: 17)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 17)
                        .stroke(Color.white.opacity(colorScheme == .dark ? 0.14 : 0), lineWidth: 1)
                )
            }.accessibilityIdentifier("home.lookup")

            LazyVGrid(columns: columns, spacing: 16) {
                shortcut(.feature("translate"), "character.bubble.fill", ru ? "Перевод" : "翻译", "home.translate")
                shortcut(.feature("listenSample"), "headphones", ru ? "Аудио" : "听读", "home.listen")
                shortcut(.feature("readingSample"), "book.fill", ru ? "Чтение" : "阅读", "home.read")
                shortcut(.hub, "square.grid.2x2.fill", ru ? "Все разделы" : "全部功能", "learning.open")
            }
            .foregroundStyle(.white)
        }.padding(.bottom, 4)
    }

    private func shortcut(_ route: LearningRoute, _ icon: String, _ title: String, _ id: String,
                          color: Color? = nil) -> some View {
        NavigationLink(value: route) {
            VStack(spacing: 7) {
                Group {
                    if id == "quick.alphabet" {
                        Text("Ая").font(.system(.title2, design: .rounded, weight: .bold))
                    } else {
                        Image(systemName: icon)
                    }
                }
                    .font(.system(size: color == nil ? 28 : 23, weight: .semibold))
                    .foregroundStyle(color ?? .white)
                    .frame(width: 46, height: color == nil ? 34 : 46)
                    .background((color ?? .clear).opacity(colorScheme == .dark ? 0.22 : 0.13), in: RoundedRectangle(cornerRadius: 15))
                Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }.accessibilityIdentifier(id)
    }

    private var challenge: some View {
        NavigationLink(value: LearningRoute.feature("stress")) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 9) {
                    Text(ru ? "Контекст · Ударение и формы" : "语境训练  ·  重音与词形")
                        .font(.caption.bold())
                        .foregroundStyle(colorScheme == .dark ? Color(red: 1.0, green: 0.78, blue: 0.52) : Color(red: 0.65, green: 0.23, blue: 0.08))
                    Text(ru ? "Где ударение?" : "重音落在哪？")
                        .font(.title2.bold())
                    Text("замок").font(.system(.title3, design: .rounded, weight: .medium))
                    Label(ru ? "Начать" : "开始挑战", systemImage: "play.fill")
                        .font(.subheadline.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 17).frame(minHeight: 42)
                        .background(Color(red: 0.83, green: 0.23, blue: 0.09), in: Capsule())
                }.padding(.leading, 18).padding(.vertical, 17).layoutPriority(1)
                Spacer(minLength: 0)
                if !large {
                    Image("StudyFox").resizable().scaledToFit()
                        .frame(maxWidth: 180).accessibilityHidden(true)
                }
            }
            .foregroundStyle(colorScheme == .dark ? Color.white : Color(red: 0.28, green: 0.15, blue: 0.12))
            .background(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color(red: 0.34, green: 0.20, blue: 0.13), Color(red: 0.24, green: 0.15, blue: 0.11)]
                        : [Color(red: 1, green: 0.96, blue: 0.85), Color(red: 1, green: 0.81, blue: 0.54)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 23)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 23)
                    .stroke(Color.orange.opacity(colorScheme == .dark ? 0.28 : 0), lineWidth: 1)
            )
        }.accessibilityIdentifier("quick.stress")
    }


    @ViewBuilder
    private var continueCard: some View {
        if let id = lastFeatureID,
           let feature = LearningFeature.all.first(where: { $0.id == id }) {
            NavigationLink(value: LearningRoute.feature(feature.id)) {
                HStack(spacing: 12) {
                    Image(systemName: feature.icon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color("PangyiAccent"))
                        .frame(width: 40, height: 40)
                        .background(Color("PangyiAccent").opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ru ? "Продолжить обучение" : "继续上次学习")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(feature.title(ru))
                            .font(.headline)
                            .foregroundStyle(.primary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                .homePanel(dark: colorScheme == .dark)
            }
            .accessibilityIdentifier("home.continue")
        } else if due > 0 {
            Button { openTab("review") } label: {
                HStack(spacing: 12) {
                    Image(systemName: "calendar.badge.exclamationmark")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.blue)
                        .frame(width: 40, height: 40)
                        .background(Color.blue.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ru ? "План на сегодня" : "今日待复习")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(ru ? "К повторению: \(due)" : "有 \(due) 条收藏等待复习")
                            .font(.headline)
                            .foregroundStyle(.primary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                .homePanel(dark: colorScheme == .dark)
            }
            .accessibilityIdentifier("home.continue.due")
        }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(ru ? "Мини-уроки" : "入门练习").font(.headline)
            LazyVGrid(columns: columns, spacing: 15) {
                shortcut(.feature("alphabet"), "textformat", ru ? "Алфавит" : "认字母", "quick.alphabet", color: .orange)
                shortcut(.feature("spelling"), "pencil.and.outline", ru ? "Правописание" : "练拼写", "quick.spelling", color: .blue)
                shortcut(.feature("grammar"), "text.book.closed.fill", ru ? "Грамматика" : "学语法", "quick.grammar", color: .teal)
                shortcut(.feature("stress"), "waveform", ru ? "Ударение" : "辨重音", "home.stress", color: .purple)
            }
        }.homePanel(dark: colorScheme == .dark)
    }

    private var advancedPractice: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(ru ? "Практика и план" : "进阶与计划").font(.headline)
            LazyVGrid(columns: columns, spacing: 15) {
                shortcut(.feature("scenario"), "bubble.left.and.bubble.right.fill", ru ? "Диалоги" : "情景口语", "home.scenario", color: .mint)
                shortcut(.feature("mock"), "checklist", ru ? "Экзамен" : "模拟考试", "home.mock", color: .red)
                shortcut(.feature("plan"), "calendar.badge.clock", ru ? "План дня" : "每日计划", "home.plan", color: .indigo)
                shortcut(.feature("checkIn"), "flame.fill", ru ? "Отметка" : "学习打卡", "home.checkIn", color: .orange)
            }
        }.homePanel(dark: colorScheme == .dark)
    }

    private var notebook: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Мои карточки" : "我的学习").font(.headline)
            NavigationLink(value: LearningRoute.feature("wordbooks")) {
                HStack(spacing: 12) {
                    Image(systemName: "books.vertical.fill").font(.title2).foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ru ? "Мои наборы слов" : "我的词书").font(.headline)
                        Text(ru ? "A1–A2 · 100 слов · Карточки и тесты" : "A1–A2 · 100 词 · 翻卡记忆与自测")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }.padding(12).background(Color.indigo.opacity(colorScheme == .dark ? 0.20 : 0.09), in: RoundedRectangle(cornerRadius: 14))
            }.accessibilityIdentifier("home.wordbooks")
            let layout = large || ru ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                NavigationLink(value: LearningRoute.feature("favorites")) {
                    counter("bookmark.fill", ru ? "Избранное" : "我的收藏", saved, .orange)
                }
                .accessibilityIdentifier("home.favorites")
                Button { openTab("review") } label: {
                    counter("calendar", ru ? "К повторению" : "待复习", due, .blue)
                }
                .accessibilityIdentifier("home.due")
            }
        }.homePanel(dark: colorScheme == .dark)
    }

    private func counter(_ icon: String, _ title: String, _ count: Int, _ tint: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(title).font(.subheadline)
            Spacer(minLength: 0)
            Text(String(count)).font(.headline.monospacedDigit())
        }
        .padding(12)
        .frame(minHeight: 48)
        .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 14))
    }
}

private extension View {
    func homePanel(dark: Bool) -> some View {
        padding(16)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(Color.primary.opacity(dark ? 0.12 : 0.04), lineWidth: 1)
            )
            .shadow(color: .black.opacity(dark ? 0.18 : 0.035), radius: 6, y: 3)
    }
}
