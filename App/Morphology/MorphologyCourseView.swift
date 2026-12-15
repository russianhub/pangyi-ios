import SwiftUI
import PangyiCore

struct MorphologyCourseView: View {
    let api: APIClient
    let ru: Bool
    let session: MorphologySession
    let startWithPractice: Bool
    @State private var course: MorphologyCourse?
    @State private var failure: LocalizedStringKey?
    @State private var attempt = 0

    var body: some View {
        Group {
            if let course {
                MorphologyHomeView(
                    ru: ru,
                    course: course,
                    session: session,
                    startWithPractice: startWithPractice
                )
            } else if let failure {
                ScrollView {
                    VStack(spacing: 18) {
                        Image(systemName: startWithPractice ? "waveform" : "tablecells")
                            .font(.largeTitle)
                        Text(ru ? "Не удалось загрузить курс" : "暂时无法加载重音与词形课")
                            .font(.headline)
                        Text(failure)
                            .foregroundStyle(.secondary)
                        Button(ru ? "Повторить" : "重新加载") {
                            self.failure = nil
                            attempt += 1
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("morphology.retry")
                        NavigationLink(value: LearningRoute.feature("stressDemo")) {
                            Text(ru ? "Демо из 4 вопросов" : "先练 4 道重音示例题")
                        }
                        .accessibilityIdentifier("morphology.demo")
                    }
                    .padding()
                }
            } else {
                ProgressView("service.loading")
            }
        }
        .task(id: attempt) {
            guard course == nil, failure == nil else { return }
            do {
                let result = try await api.morphology()
                try Task.checkCancellation()
                course = result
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
