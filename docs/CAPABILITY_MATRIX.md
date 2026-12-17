# 旁译 iOS 62 入口能力真实性矩阵（G09）

对照 `App/LearningCatalog.swift`、`App/LearningHub.swift`、`backend/src/worker.mjs` 与 `Sources/PangyiCore/` 建立本表，区分真实联网能力、系统原生能力、本机规则引擎、课程数据（在线接口，Release 不含本地回退）与本机存储/示例体验。

| 分组 | ID | 入口名称 | 能力分类 | 实际路由 / 数据来源 | 边界与说明 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 翻译 | `translate` | 中俄互译 | 真实联网 | `POST /v1/translate` (`ServiceScreens.swift`) | 300 标量上限；单击明确发送；后端 `TRANSLATE_ENABLED=false` 默认关闭防超额 |
| 翻译 | `alternatives` | 译文对照 | 真实联网 + 本地规则 | `POST /v1/translate` + `MediaDocumentViews.swift` | 依赖在线翻译与本地语体对照模板 |
| 翻译 | `camera` | 拍照翻译 | 系统能力 + 真实联网 | Vision OCR + `POST /v1/translate` (`MediaDocumentViews.swift`) | 本机 OCR 校对后手动触发翻译，不自动上传图片 |
| 翻译 | `document` | 文档翻译 | 系统能力 + 真实联网 | 本机 TXT/MD/PDF 解析 + `POST /v1/translate` | 本机读取分段，用户确认后再发翻译 |
| 翻译 | `media` | 音视频转写翻译 | 系统能力 + 真实联网 | `SFSpeechRecognizer` 本机转写 + `POST /v1/translate` | 限 60 秒内自选短片段，本机离线识别 |
| 翻译 | `interpret` | 语音对译 | 系统能力 + 真实联网 | `SFSpeechRecognizer` + `AVSpeechSynthesizer` + `/v1/translate` | 录音仅本机识别，不上传音频 |
| 翻译 | `syntax` | 句子解析 | 课程数据 + 本地规则 | `POST /v1/assist` + `AssistLanguageEngine.swift` | 逐词形态与成分标注 |
| 翻译 | `writing` | 写作纠错 | 课程数据 + 本地规则 | `POST /v1/assist` + `AssistLanguageEngine.swift` | 规则纠错与逐条采纳，非开放式大模型生成 |
| 翻译 | `simultaneous` | 同声传译 | 系统能力 + 示例体验 | `SFSpeechRecognizer` + `SpeakingModuleViews.swift` | 连续本机识别与双语字幕演示 |
| 翻译 | `aiTranslate` | AI 翻译 | 课程数据 + 真实联网 | `POST /v1/assist` + `POST /v1/translate` | 场景化译文对照与确认发送 |
| 翻译 | `slavic` | 斯拉夫语互译 | 课程数据 | `POST /v1/assist` (`AssistLanguageViews.swift`) | 斯拉夫语对照语料，非实时多语神经翻译 |
| 词典 | `dictionary` | 中俄词典 | 真实联网 | `POST /v1/lookup` (`ServiceScreens.swift`) | 120 标量上限；D1 种子词库与形态消歧，含来源与协议链接 |
| 词典 | `forms` | 变格与变位 | 课程数据 | `POST /v1/morphology` (`MorphologyHomeView.swift`) | 含 `idti` 与 `idti-directed` 等变位变格表与小测 |
| 词典 | `roots` | 同根词 | 课程数据 | `POST /v1/lexicon` (`LexiconExtensionViews.swift`) | 词根拓展与练习 |
| 词典 | `context` | 语境辨义 | 课程数据 | `POST /v1/lexicon` (`LexiconExtensionViews.swift`) | 同形词读音与词义对比 |
| 词典 | `lookup` | 快捷查词 | 真实联网 | `POST /v1/lookup` (`WordLookupSheet.swift`) | 首次明确授权与撤回，不监听剪贴板 |
| 词典 | `accentMark` | 重音标注 | 本地规则 + 课程数据 | `POST /v1/lexicon` + `RussianTextProcessor.swift` | 本地分词与重音核对 |
| 词典 | `transcription` | 音标与音节 | 本地规则 | `RussianToolsEngine.swift` (`AlphabetWritingViews.swift`) | 100% 本地音节与近似注音规则 |
| 学习 | `review` | 今日复习 | 本地持久化 | `StudyRepository` (`ReviewScreen.swift`) | 间隔复习排程，纯本地存储 |
| 学习 | `favorites` | 我的收藏 | 本地持久化 | `StudyRepository` (`LearningHub.swift`) | 词句收藏与筛选，纯本地存储 |
| 学习 | `alphabet` | 俄语字母 | 课程数据 + 系统语音 | `POST /v1/alphabet` + `AVSpeechSynthesizer` | 33 字母表与系统合成发音 |
| 学习 | `stress` | 重音练习 | 课程数据 | `POST /v1/morphology` (`MorphologyPracticeView.swift`) | 重音听辨与判位练习 |
| 学习 | `grammar` | 语法练习 | 课程数据 | `POST /v1/grammar` (`GrammarHomeView.swift`) | 17 节语法课与前置词/形容词小测 |
| 学习 | `spelling` | 拼写练习 | 课程数据 + 本地规则 | `POST /v1/wordbooks` + `StudyLoopEngine.swift` | 忽略可选重音，保留 `ё/е` 区分 |
| 学习 | `wordbooks` | 我的词书 | 课程数据 + 本地持久化 | `POST /v1/wordbooks` (`WordBooksHomeView.swift`) | 翻卡记忆、测验与错题回练 |
| 学习 | `plan` | 学习计划 | 本地持久化 | `StudyLoopViews.swift` | 每日目标与词书进度追踪 |
| 学习 | `drills` | 词汇精练 | 课程数据 + 本地规则 | `POST /v1/wordbooks` (`StudyLoopViews.swift`) | 选义、配对、听辨与填空 |
| 学习 | `games` | 单词闯关 | 课程数据 + 本地规则 | `POST /v1/wordbooks` (`Scramble/Timed/SpotError`) | 计时拼词与找错小游戏 |
| 学习 | `phonics` | 书写与拼读 | 课程数据 + 系统语音 | `POST /v1/alphabet` (`AlphabetWritingViews.swift`) | 字母描写、音节拼读与清浊辅音对比 |
| 学习 | `tutor` | 俄语问答 | 课程数据 + 本地规则 | `POST /v1/assist` (`AssistLanguageViews.swift`) | 基于课程知识库的问答，非在线大模型 |
| 学习 | `knowledge` | 搜知识点 | 课程数据 + 本地索引 | `LocalKnowledgeIndexer` (`GrammarHomeView.swift`) | 仅检索本机已加载语法/词形/考题，不发起新网搜 |
| 学习 | `filmWords` | 影视原声背词 | 课程数据 + 系统语音 | `POST /v1/resources` (`ResourcesSampleViews.swift`) | 原创示例对白与系统朗读 |
| 听口 | `listenSample` | 逐句听读 | 课程数据 + 系统语音 | `POST /v1/listening` + `AVSpeechSynthesizer` | 逐句精听与合成语音提示 |
| 听口 | `playlist` | 循环听词 | 本地持久化 + 系统语音 | `StudyRepository` + `AVSpeechSynthesizer` | 收藏/词书 `lemma` 循环播报 |
| 听口 | `podcasts` | 电台与播客 | 课程数据 + 系统语音 | `POST /v1/resources` (`ResourcesSampleViews.swift`) | 示例节目文本与本机语音合成 |
| 听口 | `dictation` | 单词与整句听写 | 课程数据 + 本地规则 | `POST /v1/listening` (`ListeningModuleViews.swift`) | 逐字差异比对与错题回练 |
| 听口 | `pronunciation` | 跟读评分 | 系统能力 + 本地规则 | `SFSpeechRecognizer` (`SpeakingModuleViews.swift`) | 本机离线识别与词级匹配分 |
| 听口 | `dialogue` | AI 语伴 | 课程数据 + 本地规则 | `POST /v1/assist` (`AssistLanguageViews.swift`) | 预设场景对话脚本与回复校验 |
| 听口 | `scenario` | 情景口语 | 课程数据 + 系统语音 | `POST /v1/speaking` (`SpeakingModuleViews.swift`) | 餐厅/医院等情景跟读与练习 |
| 听口 | `mixedSpeech` | 中俄混合朗读 | 系统能力 | `AVSpeechSynthesizer` (`ListeningModuleViews.swift`) | 纯本机分段切换中俄语音 |
| 阅读 | `readingSample` | 阅读点词 | 课程数据 + 真实联网 | `POST /v1/reading/*` + `POST /v1/lookup` | 短文点词查释义 |
| 阅读 | `articles` | 分级阅读 | 课程数据 + 真实联网 | `POST /v1/reading/list` & `article` | 分级短文、完形填空与批注 |
| 阅读 | `library` | 课本与有声书 | 课程数据 + 系统语音 | `POST /v1/resources` (`ResourcesSampleViews.swift`) | 示例章节与系统朗读 |
| 阅读 | `videos` | 视频课程与影视 | 课程数据 + 示例体验 | `POST /v1/resources` (`ResourcesSampleViews.swift`) | 结构化课程目录与脚本示例 |
| 阅读 | `notes` | 阅读笔记 | 本地持久化 | `ReadingCourse.swift` (`ReadingModuleViews.swift`) | 纯本机摘录与笔记管理 |
| 阅读 | `news` | 时事阅读 | 课程数据（示例） | `POST /v1/reading/news` (`ReadingModuleViews.swift`) | 静态示例短讯，非实时新闻抓取 |
| 考试 | `mock` | 模拟考试 | 课程数据 + 本地规则 | `POST /v1/exams` (`ExamsModuleViews.swift`) | 计时模拟与判分 |
| 考试 | `pastPapers` | 历年试题 | 课程数据 | `POST /v1/exams` (`ExamsModuleViews.swift`) | 题型练习与解析 |
| 考试 | `topics` | 语法专项 | 课程数据 | `POST /v1/exams` (`ExamsModuleViews.swift`) | 按考点筛选练习 |
| 考试 | `mistakes` | 错题回练 | 本地持久化 | `ExamsModuleViews.swift` | 纯本机错题本与回练 |
| 考试 | `scanQuestion` | 拍照搜题 | 系统能力 + 本地索引 | Vision OCR + `LocalKnowledgeIndexer` | 本机识字匹配课程考点 |
| 工具 | `typing` | 俄语打字 | 本地规则 | `computeCharactersPerMinute` (`AlphabetWritingViews.swift`) | 纯本机打字速度与记录 |
| 工具 | `cursive` | 手写体预览 | 本地规则 | `AlphabetWritingViews.swift` | 俄文手写体样式预览 |
| 工具 | `names` | 姓名音译 | 本地规则 + 系统语音 | `RussianToolsEngine.swift` | 帕拉季乌斯规则音译与试听 |
| 工具 | `dialects` | 方言地图 | 课程数据 + 系统语音 | `AlphabetWritingViews.swift` | 地区语音特征说明与示例 |
| 工具 | `widgets` | 主题与小组件 | 本地持久化 | `StudyRecordsViews.swift` | 主题偏好设置与预览 |
| 工具 | `statistics` | 学习统计 | 本地持久化 | `StudyRecordsEngine.swift` | 本机真实学习次数统计，不伪造数据 |
| 工具 | `sync` | 多端进度同步 | 本地备份导入/导出 | `LocalBackupBundle.decodeValidated` (`LocalCommunityViews.swift`) | 本机 JSON 备份校验与合并，无云端账号同步 |
| 社区 | `ranking` | 学习排行 | 本地示例 | `LocalCommunityViews.swift` | 明确标示本机模拟/个人挑战，无虚构联网榜单 |
| 社区 | `checkIn` | 学习打卡 | 本地持久化 | `StudyRecordsEngine.swift` | 本机真实打卡日期记录 |
| 社区 | `rewards` | 任务与奖励 | 本地持久化 | `LocalCommunityModels.swift` | 本机每日任务完成状态 |
| 社区 | `teams` | 组队学习 | 本地示例 | `LocalCommunityViews.swift` | 本机自定义目标与小组示例，无云端社交 |
