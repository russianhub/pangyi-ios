# 旁译双端功能状态与差异对照表（iOS vs Android）

最后更新：2026-12-19（联合开发指令 #001）

## 1. 阶段执行总览

| 阶段 | 任务 | 状态 | 说明 |
|---|---|---|---|
| 第一阶段：紧急修复 | 1. 双端完整接入 `PY-HMAC-V1` 签名 | 已完成 | 安卓新增 `PangyiRequestSigner.kt`；iOS 补齐 `API.swift/postData` 与 `CloudAccountModels.swift/postAuthorized` 签名遗漏 |
| 第一阶段：紧急修复 | 2. 统一双端 API 地址、参数、错误码及认证 | 已完成 | 统一指向 `https://pangyi-ios-api.knm376870.workers.dev`；后端 `resolveSessionUser` 与 `authenticateRequest` 兼容 Arena JWT 与不透明 Session Token；修正安卓 `identifier`/`toUserId`/`platform` 字段 |
| 第一阶段：紧急修复 | 3. 修复安卓云同步未实际调用 | 已完成 | `AccountAndRankingScreen.kt` 完整接入 `CloudAccountClient` Sync v2 卡片与显式授权开关 |
| 第一阶段：紧急修复 | 4. 排查在线翻译关闭与超时 | 已完成 | `dev` 环境开启 `TRANSLATE_ENABLED="true"`，`production` 维持安全关闭直至额度核验；后端新增 `TRANSLATE_TIMEOUT_MS`（默认 15s）超时熔断返回 `504 upstream_translation_timeout`；安卓翻译页接入真实 `/v1/translate` |
| 第一阶段：紧急修复 | 5. 隔离开发与生产 D1 数据库 | 已完成 | `wrangler.toml` 拆分 `pangyi-ru-dict-dev`（dev）与 `pangyi-ru-dict`（production） |
| 第一阶段：紧急修复 | 6. 检查现有数据库兼容性与安全迁移 | 已完成 | 新增 `backend/migrations/0002_unified_accounts_and_sync_v2.sql`、`backend/scripts/check_db_compat.mjs` 与旧库兼容自动化测试 |
| 第二阶段：数据互通 | 8 大数据域 Sync v2 + 冲突/幂等/删除/切换/兼容 | 已完成 | 后端、iOS (`CrossPlatformSyncV2.swift`)、Android (`CrossPlatformSyncBridge.kt`) 三端实现统一 Schema v2，默认关闭需用户明确授权 |
| 第三阶段：功能对齐 | 逐文件核查与核心差距补齐 + 模拟项标记 | 已完成 | 补齐安卓在线翻译/云同步/签名、iOS 账号与同步会话打通/登出接口；所有未具备真实后端的功能均明确标记 |
| 第四阶段：自动化部署 | iOS / Android / Worker CI/CD 与审批流 | 已完成 | Worker 默认部署 `dev`，`production` 走 GitHub Environment 人工审批 + 强制迁移前 D1 备份 |
| 第五阶段：交付验收 | 5 份核心文档维护 | 已完成 | 双仓库同步维护 `CROSS_PLATFORM_STATUS.md`、`API_CONTRACT.md`、`SYNC_PROTOCOL.md`、`DEPLOYMENT.md`、`REMAINING_TASKS.md` |

## 2. 逐文件功能对齐矩阵（iOS vs Android）

| 功能模块 | iOS 实现文件 | Android 实现文件 | 对齐状态 | 说明 |
|---|---|---|---|---|
| 首页与每日聚焦 | `App/StudyHome.swift` | `ui/home/StudyHomeScreen.kt`, `core/DailyStudySpotlight.kt` | 已对齐 | 统一每日词卡、快捷入口、双语标题与学习进度 |
| 学习中心导航 | `App/LearningHub.swift`, `App/LearningCatalog.swift` | `ui/learn/LearningHubScreen.kt`, `ui/navigation/PangyiApp.kt` | 已对齐 | 模块目录与学习路径一致 |
| 离线词典（210K+98K） | `Sources/PangyiCore/SQLiteLexiconStore.swift`, `App/WordLookupSheet.swift`, `App/Dictionary/LexiconExtensionViews.swift` | `core/SQLiteLexiconStore.kt`, `ui/dictionary/DictionaryScreen.kt`, `DictionaryDetailSheet.kt` | 已对齐 | 共享 `lexicon-v2` 离线 SQLite 词库与重音标注 |
| 系统划词查词 | 剪贴板/App 内划词 (`WordLookupSheet.swift`) | `ProcessTextLookupActivity.kt` (`ACTION_PROCESS_TEXT`) | 安卓特色 | 安卓支持系统级文本选择直达旁译查词 |
| 桌面小组件 | iOS Widget Extension（受签名为独立 Target，见状态标记） | `widget/PangyiDailyWidgetProvider.kt` | 安卓已内置 | 安卓自带原生桌面每日一词小组件 |
| 在线翻译与离线拆解 | `Sources/PangyiCore/Translation.swift`, `App/ServiceScreens.swift` | `ui/translate/TranslateCompareScreen.kt`, `core/CloudAccountClient.kt` | 已对齐 | 双端均已接入 `/v1/translate`（带 `PY-HMAC-V1` 签名与 504 超时诊断）+ 离线词形拆解 |
| 字母表与书写 | `App/Alphabet/*.swift`, `App/Tools/AlphabetWritingViews.swift` | `ui/alphabet/AlphabetScreens.kt` | 已对齐 | 33 字母表、发音与测验 |
| 词书与闪卡 | `App/WordBooks/*.swift` | `ui/wordbooks/WordBooksScreens.kt` | 已对齐 | 词书进度纳入 Sync v2 跨端同步 |
| 艾宾浩斯间隔复习 | `App/ReviewScreen.swift`, `Sources/PangyiCore/EbbinghausReviewEngine.swift` | `ui/review/ReviewScreen.kt`, `core/EbbinghausEngine.kt` | 已对齐 | 复习阶段、下次复习日、正误次数纳入 Sync v2 |
| 语法与变格变位 | `App/Grammar/*.swift`, `App/Morphology/*.swift` | `ui/grammar/GrammarScreens.kt`, `ui/morphology/MorphologyScreens.kt` | 已对齐 | 离线语法课与词形变化训练 |
| 听力与口语 | `App/Listening/ListeningModuleViews.swift`, `App/Speaking/SpeakingModuleViews.swift` | `ui/listening/ListeningScreens.kt`, `ui/speaking/SpeakingScreens.kt` | 已对齐 | 本地课程 + TTS 朗读；无云端收费 ASR |
| 阅读与笔记 | `App/Reading/ReadingModuleViews.swift` | `ui/reading/ReadingScreens.kt` | 已对齐 | 阅读进度与笔记纳入 Sync v2 |
| 考试与错题本 | `App/Exams/ExamsModuleViews.swift` | `ui/exams/ExamsScreens.kt` | 已对齐 | 错题 ID 与考试成绩纳入 Sync v2 |
| 账号、自习室排行与加油 | `App/Auth/AuthAccountViews.swift`, `App/Community/StudyArenaViews.swift` | `ui/account/AccountAndRankingScreen.kt`, `core/StudyArenaEngine.kt` | 已对齐 | 统一注册/登录/登出、西伯利亚铁路站点排行、每日加油与平台标签 |
| 跨端云同步（Sync v2） | `App/Community/LocalCommunityViews.swift`, `Sources/PangyiCore/CrossPlatformSyncV2.swift` | `ui/account/AccountAndRankingScreen.kt`, `core/CrossPlatformSyncBridge.kt` | 已对齐 | 8 大数据域、显式授权开关、409 冲突自动合并、幂等重试、墓碑删除 |
| 工具与辅助（打字/重音/导出） | `App/Assist/AssistLanguageViews.swift`, `App/Media/MediaDocumentViews.swift`, `App/Records/StudyRecordsViews.swift` | `ui/tools/ToolsAndAssistScreens.kt`, `core/ExportUtils.kt`, `ui/settings/SettingsScreen.kt` | 基本对齐 | iOS 另有本地组队演示与媒体练习，均已诚实标注本机范围 |

## 3. 示例功能、模拟数据与占位页面核查清单（禁止虚假实现）

| 模块 / 页面 | 所在平台 | 当前实现性质 | 诚实状态标记与处理方式 |
|---|---|---|---|
| 在线翻译 (`/v1/translate`) | 后端 + 双端 | **真实服务（dev 已启用，prod 待审批开启）** | 生产环境 `TRANSLATE_ENABLED="false"` 防止未核验免费额度前产生异常流量；前端明确提示 429 服务暂未开启或 504 超时 |
| 账号、自习室排行、云同步 (`/v1/arena/*`, `/v1/sync/*`) | 后端 + 双端 | **真实 Cloudflare Worker + D1 服务** | 双端已接入真实 API 与 `PY-HMAC-V1` 签名；仅在设备离线/后端不可达时自动降级并明确提示「离线模式」 |
| 新闻短文样本 (`reading/news`) | 后端 + iOS | **明确标注的原创教学样本** | 自动化测试 `reading-course.test.mjs` 强制校验无伪造外部 URL，界面明确标示为教学示例 |
| 本地组队学习 (`LocalTeamDemoView`) | iOS | **本机演示（无多人群组后端）** | 界面顶部保留 `LocalOnlyBanner`（橙色离线提示）与「本机演示」标题，未伪造多人实时群聊 |
| iOS 桌面小组件 (Widget Extension) | iOS | **未具备独立签名的 Extension Target** | `StudyRecordsViews.swift` 明确声明当前为未签名构建，不包含 Widget Extension |
| 离线伴学排行榜兜底 (`StudyArenaFallbackBuilder`) | iOS / Android | **仅离线无网络时的本地演示兜底** | 仅当联网请求失败时展示，并明确带有 `isOfflineFallback` 离线标识，不冒充实时在线用户 |
| 云端语音评测 / 云端 OCR | 双端 | **不引入（0 元/月约束）** | 仅使用系统原生本地 TTS / 本地音频与文本比对，不接入收费第三方云 ASR/OCR API |
