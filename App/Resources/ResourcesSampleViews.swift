import PangyiCore
import SwiftUI

@MainActor
final class ResourcesSession: ObservableObject {
    @Published private(set) var dataset: ResourcesSampleDataset?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    func load(api: APIClient, ru: Bool) async {
        if dataset != nil || isLoading { return }
        isLoading = true
        defer { isLoading = false }
        do {
            dataset = try await api.resources()
            errorMessage = nil
        } catch {
            errorMessage = ru ? "Не удалось загрузить примеры ресурсов." : "暂时无法加载资源示例。"
        }
    }
}

private struct SelectedResourceWord: Identifiable {
    let id = UUID()
    let token: RussianTextToken
    let sentence: String
}

private struct OriginalSampleBanner: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "sparkles.rectangle.stack")
                .foregroundStyle(.teal)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct ResourceLibraryView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ResourcesSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedWord: SelectedResourceWord?
    @State private var favVersion = 0
    @State private var selectedLevel = "ALL"

    private let levels = ["ALL", "A1", "A2", "B1", "B2"]

    var body: some View {
        let _ = favVersion
        List {
            Section {
                OriginalSampleBanner(text: session.dataset?.externalMediaNotice ?? "旁译原创示例 · 点击俄语词可查词，支持本机收藏与本机朗读。")
                Picker(ru ? "Уровень" : "难度筛选", selection: $selectedLevel) {
                    ForEach(levels, id: \.self) { level in
                        Text(level == "ALL" ? (ru ? "Все" : "全部") : level).tag(level)
                    }
                }
                .pickerStyle(.segmented)
            }
            if let allTexts = session.dataset?.libraryTexts {
                let texts = selectedLevel == "ALL" ? allTexts : allTexts.filter { $0.level == selectedLevel }
                ForEach(texts) { doc in
                    Section("\(doc.level) · \(doc.titleZh)") {
                        Text(doc.titleRu).font(.headline)
                        ForEach(doc.paragraphs) { para in
                            VStack(alignment: .leading, spacing: 6) {
                                RussianInteractiveText(text: para.ru) { token in
                                    selectedWord = SelectedResourceWord(token: token, sentence: para.ru)
                                }
                                Text(para.zh).font(.footnote).foregroundStyle(.secondary)
                                HStack {
                                    Button {
                                        _ = speech.speakRussian(para.ru, lineID: para.id, rate: 0.45, ru: ru)
                                    } label: {
                                        Label(ru ? "Слушать" : "朗读", systemImage: "speaker.wave.2.fill").font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                    Spacer()
                                    let item = StudyItem(id: "sentence:lib:\(para.id)", kind: .sentence, russianText: para.ru, chineseMeaning: para.zh)
                                    let saved = store.contains(id: item.id)
                                    Button {
                                        _ = store.toggleFavorite(item)
                                        favVersion += 1
                                    } label: {
                                        Label(saved ? (ru ? "В избранном" : "已收藏") : (ru ? "Сохранить" : "收藏本句"), systemImage: saved ? "star.fill" : "star")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            } else if session.isLoading {
                ProgressView()
            } else if let error = session.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(ru ? "Библиотека примеров" : "原创文库")
        .accessibilityIdentifier("screen.library")
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.speakRussian($0, ru: ru) }
            )
        }
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }
}

struct ResourceVideosView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ResourcesSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedWord: SelectedResourceWord?
    @State private var favVersion = 0

    var body: some View {
        List {
            Section {
                OriginalSampleBanner(text: ru ? "Оригинальные диалоги Pangyi без внешних видеопотоков." : "旁译原创示例 · 仅提供原创情景对白与本机朗读，不包含外部影视播放地址。")
            }
            if let dialogues = session.dataset?.videoDialogues {
                ForEach(dialogues) { dlg in
                    Section(dlg.titleZh) {
                        Text(dlg.titleRu).font(.headline)
                        Text(dlg.sceneNoteZh).font(.caption).foregroundStyle(.secondary)
                        ForEach(dlg.lines) { line in
                            VStack(alignment: .leading, spacing: 6) {
                                if let speaker = line.speaker {
                                    Text(speaker).font(.caption.bold()).foregroundStyle(.teal)
                                }
                                RussianInteractiveText(text: line.ru) { token in
                                    selectedWord = SelectedResourceWord(token: token, sentence: line.ru)
                                }
                                Text(line.zh).font(.footnote).foregroundStyle(.secondary)
                                HStack {
                                    Button {
                                        _ = speech.speakRussian(line.ru, lineID: line.id, rate: 0.45, ru: ru)
                                    } label: {
                                        Label(ru ? "Озвучить" : "朗读对白", systemImage: "speaker.wave.2.fill").font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                    Spacer()
                                    let item = StudyItem(id: "sentence:vid:\(line.id)", kind: .sentence, russianText: line.ru, chineseMeaning: line.zh)
                                    let saved = store.contains(id: item.id)
                                    Button {
                                        _ = store.toggleFavorite(item)
                                        favVersion += 1
                                    } label: {
                                        Image(systemName: saved ? "star.fill" : "star")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            } else if session.isLoading {
                ProgressView()
            } else if let error = session.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .id(favVersion)
        .navigationTitle(ru ? "Оригинальные диалоги" : "情景对白示例")
        .accessibilityIdentifier("screen.videos")
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.speakRussian($0, ru: ru) }
            )
        }
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }
}

struct ResourceFilmWordsView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ResourcesSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedWord: SelectedResourceWord?
    @State private var favVersion = 0

    var body: some View {
        List {
            Section {
                OriginalSampleBanner(text: ru ? "Оригинальные примеры разговорных слов Pangyi." : "旁译原创示例 · 高频口语与对白词卡，支持点词查询与本机收藏，不含外部影视片段。")
            }
            if let words = session.dataset?.filmWords {
                ForEach(words) { word in
                    let favItem = word.makeFavoriteStudyItem()
                    let saved = store.contains(id: favItem.id)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(word.wordRu).font(.headline)
                            Text("— \(word.meaningZh)").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                _ = speech.speakRussian(word.wordRu, lineID: word.id, rate: 0.45, ru: ru)
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }
                            .buttonStyle(.borderless)
                            Button {
                                _ = store.toggleFavorite(favItem)
                                favVersion += 1
                            } label: {
                                Image(systemName: saved ? "star.fill" : "star")
                                    .foregroundStyle(saved ? .yellow : .secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                        Text(word.tagZh).font(.caption2).foregroundStyle(.teal)
                        RussianInteractiveText(text: word.sampleLineRu) { token in
                            selectedWord = SelectedResourceWord(token: token, sentence: word.sampleLineRu)
                        }
                        Text(word.sampleLineZh).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            } else if session.isLoading {
                ProgressView()
            } else if let error = session.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .id(favVersion)
        .navigationTitle(ru ? "Слова из диалогов" : "对白高频词")
        .accessibilityIdentifier("screen.filmWords")
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.speakRussian($0, ru: ru) }
            )
        }
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }
}

struct ResourcePodcastsView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ResourcesSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedWord: SelectedResourceWord?
    @State private var favVersion = 0

    var body: some View {
        List {
            Section {
                OriginalSampleBanner(text: ru ? "Оригинальные мини-аудиотексты Pangyi. Внешние радиопотоки не используются." : "旁译原创示例 · 本机语音逐句播放，不接入外部广播或播客流。")
            }
            if let episodes = session.dataset?.podcastEpisodes {
                ForEach(episodes) { ep in
                    Section(ep.titleZh) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ep.titleRu).font(.headline)
                                Text(ep.durationLabel).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                let allRu = ep.transcript.map(\.ru).joined(separator: " ")
                                _ = speech.speakRussian(allRu, lineID: ep.id, rate: 0.45, ru: ru)
                            } label: {
                                Label(ru ? "Всё" : "连播", systemImage: "play.circle.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        ForEach(ep.transcript) { line in
                            VStack(alignment: .leading, spacing: 6) {
                                RussianInteractiveText(text: line.ru) { token in
                                    selectedWord = SelectedResourceWord(token: token, sentence: line.ru)
                                }
                                Text(line.zh).font(.footnote).foregroundStyle(.secondary)
                                HStack {
                                    Button {
                                        _ = speech.speakRussian(line.ru, lineID: line.id, rate: 0.45, ru: ru)
                                    } label: {
                                        Label(ru ? "Фраза" : "单句朗读", systemImage: "speaker.wave.2").font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                    Spacer()
                                    let item = StudyItem(id: "sentence:pod:\(line.id)", kind: .sentence, russianText: line.ru, chineseMeaning: line.zh)
                                    let saved = store.contains(id: item.id)
                                    Button {
                                        _ = store.toggleFavorite(item)
                                        favVersion += 1
                                    } label: {
                                        Image(systemName: saved ? "star.fill" : "star")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            } else if session.isLoading {
                ProgressView()
            } else if let error = session.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .id(favVersion)
        .navigationTitle(ru ? "Мини-подкасты" : "原创听力小段")
        .accessibilityIdentifier("screen.podcasts")
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.speakRussian($0, ru: ru) }
            )
        }
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }
}
