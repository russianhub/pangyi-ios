import SwiftUI
import PangyiCore

struct AlphabetCourse: View {
    let api: APIClient
    let ru: Bool
    @State private var letters: [RussianLetter] = []
    @State private var failure: LocalizedStringKey?
    @State private var attempt = 0

    var body: some View {
        Group {
            if !letters.isEmpty {
                AlphabetHomeView(ru: ru, letters: letters)
            } else if let failure {
                ScrollView {
                    VStack(spacing: 18) {
                        Image(systemName: "book.closed").font(.largeTitle)
                        Text(ru ? "Алфавит пока недоступен" : "暂时无法加载字母课").font(.headline)
                        Text(failure).foregroundStyle(.secondary)
                        Button(ru ? "Повторить" : "重新加载") {
                            self.failure = nil
                            attempt += 1
                        }.buttonStyle(.borderedProminent)
                        NavigationLink(value: LearningRoute.feature("alphabetDemo")) {
                            Text(ru ? "Демо из 4 вопросов" : "先练 4 道字母示例题")
                        }
                    }.padding()
                }
            } else {
                ProgressView("service.loading")
            }
        }
        .task(id: attempt) {
            guard letters.isEmpty, failure == nil else { return }
            do {
                let result = try await api.alphabet()
                try Task.checkCancellation()
                letters = result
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
