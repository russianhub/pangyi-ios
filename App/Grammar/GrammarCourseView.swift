import SwiftUI
import PangyiCore

struct GrammarCourseView: View {
    let api: APIClient
    let ru: Bool
    let session: GrammarSession
    let searchFirst: Bool
    var initialLessonID: String? = nil
    var openFeature: ((String) -> Void)? = nil

    @State private var course: GrammarCourse?
    @State private var paradigms: [MorphologyParadigm] = []
    @State private var examQuestions: [ExamQuestion] = []
    @State private var failure: LocalizedStringKey?
    @State private var attempt = 0

    var body: some View {
        Group {
            if let course {
                GrammarHomeView(
                    ru: ru,
                    course: course,
                    session: session,
                    searchFirst: searchFirst,
                    paradigms: paradigms,
                    examQuestions: examQuestions,
                    initialLessonID: initialLessonID,
                    openFeature: openFeature
                )
            } else if let failure {
                ScrollView {
                    VStack(spacing: 18) {
                        Image(systemName: "book.closed").font(.largeTitle)
                        Text(ru ? "Не удалось загрузить курс" : "暂时无法加载语法课").font(.headline)
                        Text(failure).foregroundStyle(.secondary)
                        Button(ru ? "Повторить" : "重新加载") {
                            self.failure = nil
                            attempt += 1
                        }.buttonStyle(.borderedProminent)
                        NavigationLink(value: LearningRoute.feature("grammarDemo")) {
                            Text(ru ? "Демо из 4 вопросов" : "先练 4 道语法示例题")
                        }
                    }.padding()
                }
            } else {
                ProgressView("service.loading")
            }
        }
        .task(id: attempt) {
            guard course == nil, failure == nil else { return }
            do {
                let result = try await api.grammar()
                try Task.checkCancellation()
                course = result
                if searchFirst {
                    if let morph = try? await api.morphology() {
                        paradigms = morph.paradigms
                    }
                    if let ex = try? await api.exams() {
                        examQuestions = ex.questions
                    }
                }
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
