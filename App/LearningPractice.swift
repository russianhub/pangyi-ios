import SwiftUI

struct LearningPractice: View {
    let id: String
    let ru: Bool

    @State private var position = 0
    @State private var answers: [Int] = []
    private let accent = Color("PangyiAccent")

    private func localized(_ zh: String, _ russian: String) -> String {
        ru ? russian : zh
    }

    var body: some View {
        let lesson = content
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(localized("示例体验 · 退出练习后不保留进度", "Демо · При выходе прогресс не сохраняется"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if lesson.questions.isEmpty {
                    Text(localized("暂无练习", "Пока нет упражнений"))
                } else if position < lesson.questions.count {
                    exercise(lesson.questions[position], total: lesson.questions.count)
                } else {
                    result(lesson.questions)
                }
            }
            .padding()
            .frame(maxWidth: 640, alignment: .leading)
        }
        .id(position)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(lesson.title)
        .navigationBarTitleDisplayMode(.inline)
        .tint(accent)
    }

    private func exercise(_ question: Question, total: Int) -> some View {
        let selected = answers.indices.contains(position) ? answers[position] : nil
        return VStack(alignment: .leading, spacing: 16) {
            ProgressView(value: Double(answers.count), total: Double(total)) {
                Text(localized("第 \(position + 1) 题，共 \(total) 题", "Вопрос \(position + 1) из \(total)"))
                    .font(.subheadline.monospacedDigit())
            }
            Text(question.prompt)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

            ForEach(question.options.indices, id: \.self) { index in
                Button {
                    guard answers.count == position else { return }
                    answers.append(index)
                } label: {
                    HStack {
                        Text(question.options[index])
                            .font(.title3)
                            .foregroundStyle(.primary)
                        Spacer()
                        if selected != nil && index == question.correct {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(accent)
                                .accessibilityLabel(Text(localized("正确答案", "Правильный ответ")))
                        } else if selected == index {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.red)
                                .accessibilityLabel(Text(localized("你的选择有误", "Ваш ответ неверен")))
                        } else {
                            Image(systemName: "circle").foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding()
                    .background(Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("lesson.answer.\(index)")
                .disabled(selected != nil)
            }

            if let selected {
                let correctText = question.options.indices.contains(question.correct)
                    ? question.options[question.correct]
                    : ""
                VStack(alignment: .leading, spacing: 8) {
                    Text(selected == question.correct
                         ? localized("答对了", "Верно")
                         : localized("正确答案是 \(correctText)",
                                     "Правильный ответ — \(correctText)"))
                        .font(.headline)
                    Text(question.explanation)
                }
                .accessibilityElement(children: .combine)

                Button {
                    guard answers.count == position + 1 else { return }
                    position += 1
                } label: {
                    Text(position + 1 == total
                         ? localized("查看结果", "Посмотреть результат")
                         : localized("下一题", "Далее"))
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("lesson.next")
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
    }

    private func result(_ questions: [Question]) -> some View {
        let responses = answers
        let score = questions.indices.filter {
            responses.indices.contains($0) && responses[$0] == questions[$0].correct
        }.count
        return VStack(alignment: .leading, spacing: 16) {
            Text(localized("练习完成", "Упражнение завершено"))
                .font(.title2.bold())
            Text(localized("答对 \(score) / \(questions.count) 题", "Верных ответов — \(score) из \(questions.count)"))
                .font(.headline)
            Button {
                answers.removeAll()
                position = 0
            } label: {
                Label(localized("重新练习", "Пройти ещё раз"), systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            ForEach(questions.indices, id: \.self) { index in
                let question = questions[index]
                let picked = responses.indices.contains(index) ? responses[index] : nil
                if let picked, picked != question.correct {
                    let pickedText = question.options.indices.contains(picked) ? question.options[picked] : "—"
                    let correctText = question.options.indices.contains(question.correct) ? question.options[question.correct] : "—"
                    Divider()
                    Text(question.prompt).font(.headline)
                    Text("\(pickedText) → \(correctText)")
                        .font(.title3)
                    Text(question.explanation).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private extension LearningPractice {
    struct Question {
        let prompt: String
        let options: [String]
        let correct: Int
        let explanation: String

        init(_ prompt: String, _ options: [String], _ correct: Int, _ explanation: String) {
            self.prompt = prompt
            self.options = options
            self.correct = correct
            self.explanation = explanation
        }
    }

    var content: (title: String, questions: [Question]) {
        switch id {
        case "stress":
            return (localized("单词重音", "Ударение"), [
                Question(localized("“牛奶”的重音在哪？", "Как поставить ударение в слове «молоко»?"),
                         ["мо́локо", "моло́ко", "молоко́"], 2,
                         localized("молоко́ 的重音在最后一个 о 上。", "В слове молоко́ ударение падает на последнее о.")),
                Question(localized("Он ___ маме.（他给妈妈打电话。）", "Он ___ маме. Где ударение?"),
                         ["звони́т", "зво́нит"], 0,
                         localized("звони́ть 变成第三人称单数时，重音仍在 и 上。", "В форме звони́т, как и в инфинитиве звони́ть, ударение падает на и.")),
                Question(localized("山上有一座城堡。На горе стоит ___.", "На горе стоит средневековый ___."),
                         ["замо́к", "за́мок"], 1,
                         localized("за́мок 是城堡，замо́к 是锁。", "За́мок — это крепость, а замо́к нужен, чтобы запереть дверь.")),
                Question(localized("选择“城市”的复数主格形式。", "Выберите форму именительного падежа множественного числа слова «город»."),
                         ["го́рода", "горо́да", "города́"], 2,
                         localized("复数主格是 города́，单数属格是 го́рода。", "Многие города́ — множественное число. Центр го́рода — родительный падеж единственного числа."))
            ])
        case "grammar":
            return (localized("语法练习", "Грамматика"), [
                Question("Я живу в ___.",
                         ["Москва", "Москве", "Москву"], 1,
                         localized("表示居住地点，в 后接前置格，Москва 变为 Москве。", "Где я живу? После «в» нужен предложный падеж — в Москве.")),
                Question("Мы идём в ___ за хлебом.",
                         ["магазин", "магазине", "магазина"], 0,
                         localized("表示目的地时，в 后接宾格。магазин 是非动物阳性名词，单数宾格与主格同形。", "Куда идём? В магазин. У неодушевлённого существительного «магазин» винительный падеж совпадает с именительным.")),
                Question("У меня нет ___.",
                         ["билет", "билету", "билета"], 2,
                         localized("нет 后接属格。билет 的单数属格是 билета。", "После «нет» нужен родительный падеж — нет билета.")),
                Question("Вчера Анна ___ письмо.",
                         ["написал", "написала", "написали"], 1,
                         localized("过去时动词与主语的性、数一致。Анна 是阴性单数，所以用 написала。", "В прошедшем времени глагол согласуется с подлежащим. Анна — женский род, единственное число, поэтому «написала»."))
            ])
        case "spelling":
            return (localized("拼写练习", "Правописание"), [
                Question(localized("补全 маш_на（汽车）", "Какая буква пропущена в слове «маш_на»?"),
                         ["ы", "и"], 1,
                         localized("ши 用 и 拼写，完整单词是 машина。", "Сочетание ши пишется с и — машина.")),
                Question(localized("补全 ча_ка（杯子）。", "Какая буква пропущена в слове «ча_ка»?"),
                         ["ш", "щ", "ж"], 0,
                         localized("чашка 中写 ш，可以联想同根词 чаша。", "В слове «чашка» пишется ш, как в родственном слове «чаша».")),
                Question(localized("哪种拼法表示“家庭”？", "Как правильно написать слово со значением «родные люди»?"),
                         ["семя", "семъя", "семья"], 2,
                         localized("семья 用分隔软音符号 ь。семя 是另一个词，意思是种子。", "В слове «семья» перед я стоит разделительный мягкий знак. Семя — это то, из чего вырастает растение.")),
                Question(localized("补全 ду_（橡树）。", "Какая буква пропущена в названии дерева «ду_»?"),
                         ["п", "б"], 1,
                         localized("词尾 б 读成清音。用复数 дубы́ 检查，就能听出 б。", "На конце слова дуб слышится [п]. В проверочном слове дубы́ перед гласным отчётливо слышно [б]."))
            ])
        case "alphabet":
            return (localized("俄语字母", "Алфавит"), [
                Question(localized("哪个是大写 Б 对应的小写字母？", "Какая строчная буква соответствует заглавной Б?"),
                         ["в", "б", "д"], 1,
                         localized("Б 的小写是 б，例如 банан 的首字母。в 对应 В。", "Б и б — одна буква, как в слове «банан». Строчная в соответствует В.")),
                Question(localized("哪个字母是元音字母？", "Какая буква гласная?"),
                         ["Ю", "Й", "Ц"], 0,
                         localized("Ю 是元音字母，如 юг（南方）中的 ю。Й 和 Ц 是辅音字母。", "Ю — гласная буква, например в слове «юг». Й и Ц — согласные.")),
                Question(localized("按俄语字母表顺序，Е 后面紧跟哪个字母？", "Какая буква идёт сразу после Е в русском алфавите?"),
                         ["Ж", "Э", "Ё"], 2,
                         localized("这一段顺序是 Д、Е、Ё、Ж。Е 和 Ё 是两个不同的字母。", "Порядок такой — Д, Е, Ё, Ж. Е и Ё — разные буквы.")),
                Question(localized("哪个是软音符号？", "Как выглядит мягкий знак?"),
                         ["Ъ", "Ь", "Ы"], 1,
                         localized("Ь 是软音符号，如 день（一天）中的 ь 表示 н 要读成软辅音。", "Ь — мягкий знак. В слове «день» он обозначает мягкость согласного н."))
            ])
        default:
            return (localized("练习", "Упражнение"), [])
        }
    }
}
