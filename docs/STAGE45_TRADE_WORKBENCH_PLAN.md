# Stage 45 外贸商务助手（Trade & Business Workbench）实施方案

日期：2026-12-26（对应总指令 `#007`）
硬约束：新增云成本 **0 元/月**、100% 隐私保护（合同/报价/证件/客户私聊禁止进入公共翻译缓存与日志）、离线优先。

## 1. 现有可复用资产（核验自 `07c1f7a` / `fbeafcb`）

- **数据层**：`backend/data/assist-course.json`（含 `slavicPhrases` 20 条、`tutorQA` 14 条、`dialoguePrompts` 8 条）、`backend/data/lexicon-extensions.json`、`lexicon-v2` 双库（210K + 98K 离线 SQLite）。
- **iOS 端**：`App/Assist/AssistLanguageViews.swift`、`Sources/PangyiCore/SQLiteLexiconStore.swift`、`Translation.swift`、`CrossPlatformSyncV2.swift`、`ProEntitlementEngine.swift`。
- **Android 端**：`ui/tools/ToolsAndAssistScreens.kt`、`core/SQLiteLexiconStore.kt`、`ui/translate/TranslateCompareScreen.kt`、`core/CrossPlatformSyncBridge.kt`、`core/ProEntitlementEngine.kt`、`core/ExportUtils.kt`、`core/RussianTtsManager.kt`、`ProcessTextLookupActivity.kt`。
- **安全与后端底座**：`POST /v1/translate`（已完成 P0-5.2 默认关闭缓存 + 敏感词/PII/长文本旁路 `BYPASS-PRIVATE` + 免费 10 / Pro 100 / 全局 300 额度护栏）。

## 2. 核心功能模块（4 大场景，离线优先）

1. **商务高频术语与缩略语速查（离线 JSON）**
   - 覆盖 Incoterms（EXW/FOB/CIF/DDP/DAP）、报关清关（ТН ВЭД / ГТД / инвойс / упаковочный лист）、结算（аккредитив / предоплата / SWIFT / рубль-юань）、物流与验货（ОТК / рекламация / акт приемки）。
   - 每条含：俄语带重音原词（`U+0301`）、中文释义、商务例句、常见误用提示、本地 TTS 朗读与一键加入生词本。
2. **外贸沟通模板库（离线参数化填空）**
   - 6 大场景：首次开发信、报价/议价（PI/报价单）、催款与账期沟通、发货/物流通知、质量异议/售后赔付、展会邀约与会后跟进。
   - 全部模板在本地进行变量替换（产品名、数量、单价、交期、港口、币种），**零网络上传**；支持一键复制中俄双语对照文本与本地朗读。
3. **商务合同/邮件关键句式风险提示（本地规则引擎）**
   - 在客户端离线检测输入文本中的高风险条款关键词（如 `штраф/пеня` 违约金、`форс-мажор` 不可抗力、`подсудность/арбитраж` 管辖仲裁、`100% предоплата` 全额预付、`исключительное право` 排他权），仅做术语释义与核对清单提醒（明确标注“非正式法律意见”）。
4. **受隐私保护的商务翻译桥接（复用 `/v1/translate`）**
   - 显式提示用户“商务原文含商业/个人信息，发送将走加密通道且不写入公共缓存与日志”；默认优先用本地术语表匹配高亮。
   - 服务端已通过 `isSafeForPublicTranslationCache` 对含 `合同/报价单/发票/договор/контракт/инн/invoice`、数字串与长文本强制返回 `X-Pangyi-Translate-Cache: BYPASS-PRIVATE`。

## 3. 零新增成本架构与数据同步

- **新增数据文件**：`backend/data/trade-workbench.json`（打包进双端离线资源 `App/OfflineData/` 与 Android `assets/`，约 80–120 KB，0 云端存储/带宽增量）。
- **后端改动**：**无需新增 D1 表或收费 API**；仅复用现有 `/v1/translate`（受 10/100/300 配额与 `BYPASS-PRIVATE` 保护）与 Sync v2（用户主动收藏的商务词条沿用既有 `wordbook` 同步域，不新增敏感合同正文云存储）。
- **商业化切分（可选，遵循克制原则）**：基础术语速查、常用模板与本地 TTS 免费开放；完整高频行业模板包（如机电/建材/汽配/电商多包）及一键导出 CSV/Anki 词表作为 Pro 权益亮点，不锁死核心学习功能。

## 4. 分阶段实施顺序与验收标准

| 批次 | 交付内容 | 自动化校验 |
|---|---|---|
| **45-A（离线数据与契约）** | `backend/data/trade-workbench.json`（≥ 80 条外贸术语、≥ 24 套双语参数化模板、≥ 12 条风险条款提示规则）+ `backend/tests/trade-workbench.test.mjs` | 校验全部 `U+0301` 重音落在西里尔元音、无虚假外部链接、无个人隐私样本 |
| **45-B（iOS 端）** | 在 `App/Assist/` 新增 `TradeWorkbenchView.swift` 并在学习中心/工具页挂载入口 | 离线零网络可用、复用 `SQLiteLexiconStore` 与 `AVSpeechSynthesizer` |
| **45-C（Android 端）** | 在 `ui/tools/` 新增 `TradeWorkbenchScreen.kt`，复用 `ExportUtils.kt` 与 `RussianTtsManager.kt` | 离线可用、支持 `ProcessTextLookupActivity` 联动查词 |
| **45-D（回归与文档）** | 联跑非 SQLite 测试与隐私回归（确认商务模板发送翻译触发 `BYPASS-PRIVATE`） | 更新 `FEATURE_MATRIX.md`、`STAGE_PROGRESS.md`、`TEST_REPORT.md` |
