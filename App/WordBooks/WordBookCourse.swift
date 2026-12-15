import SwiftUI
import PangyiCore

struct WordBookCourse: View {
    let api: APIClient
    let ru: Bool
    let store: StudyRepository
    let session: WordBooksSession
    @State private var books: [WordBook] = []
    @State private var failure: LocalizedStringKey?
    @State private var attempt = 0

    var body: some View {
        Group {
            if !books.isEmpty {
                WordBooksHomeView(ru: ru, books: books, studyRepository: store, session: session)
            } else if let failure {
                ScrollView {
                    VStack(spacing: 18) {
                        Image(systemName: "book.closed").font(.largeTitle)
                        Text(ru ? "Не удалось загрузить наборы" : "暂时无法加载词书").font(.headline)
                        Text(failure).foregroundStyle(.secondary)
                        Button(ru ? "Повторить" : "重新加载") {
                            self.failure = nil
                            attempt += 1
                        }.buttonStyle(.borderedProminent)
                    }.padding()
                }
            } else {
                ProgressView("service.loading")
            }
        }
        .task(id: attempt) {
            guard books.isEmpty, failure == nil else { return }
            do {
                let result = try await api.wordBooks()
                try Task.checkCancellation()
                books = result
            } catch {
                guard !Task.isCancelled else { return }
                switch error as? ServiceError {
                case .timeout: failure = "service.timeout"
                case .offline: failure = "service.offline"
                case .unconfigured: failure = "service.unconfigured"
                default: failure = "service.unavailable"
                }
            }
        }
    }
}
