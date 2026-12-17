# 旁译 iOS P3 边界与架构设计方案（X17–X24）

> 状态：架构设计草案（v0.1 发布范围之外；不改变当前零账号、零追踪、零付费外部模型、Cloudflare 免费额度优先的 P0/P1/P2 边界）。

## 1. 总体边界原则

1. **真实性红线**：未接入真实云端服务、真实版权媒体或真实外部模型前，所有 P3 入口必须沿用 `docs/CAPABILITY_MATRIX.md` 的真实标注，严禁以伪造网络延迟、虚构在线人数/榜单或无授权媒体充当云能力。
2. **隐私与合规红线**：当前 `App/PrivacyInfo.xcprivacy` 为零追踪、零数据收集、`4+` 分级。任何引入账号登录（`X17`）、班级作业（`X18`）或公开 UGC 社区（`X19`）的改动，都必须在上线前同步更新隐私清单、App Store 隐私营养标签、年龄分级评估与服务端数据删除接口。
3. **成本红线**：Cloudflare Workers AI 免费额度仍为 10,000 Neurons/天；P3 中涉及高并发同步、AI 语伴、音视频托管或商业化能力，必须先做成本隔离与独立配额开关，不得挤占核心 `/v1/translate` 与 `/v1/lookup` 额度。

## 2. X17–X24 分模块架构与准入条件

| 编号 | 主题 | 当前基线 | P3 目标架构 | 前置准入条件（阻塞项） |
| --- | --- | --- | --- | --- |
| **X17** | 账号与多设备 | 本机 `LocalBackupBundle` JSON 导入/导出（`sync`），无账号 | **优先走 Apple 原生 iCloud Private Database（CloudKit）**：零自建密码库、零额外服务器成本、天然复用 `StudyItem`/`LearnerProfile`/`CustomWordBookDeck` 稳定 ID（`FNV-1a`）做 LWW 冲突合并；仅在需跨安卓/Web 时再引入 Sign in with Apple + D1 同步 API | 确定是否仅服务 Apple 生态（CloudKit）或需要跨端账号；同步更新 `PrivacyInfo.xcprivacy` 与账号注销流程 |
| **X18** | 老师和班级 | 无云端班级 | 轻量化「题包分发 + 匿名成绩导出」架构：教师端生成签名 JSON 作业包（复用 `ExamCourse`/`GrammarCourse` schema），学生端通过 `PangyiDeepLink` 导入完成并导出脱敏报告，暂不建实时聊天室 | 明确 B 端/校园合规与未成年人保护要求 |
| **X19** | 学习社区与帮助 | `ranking`/`teams` 明确为本机目标与示例 | 拆分为两层：**帮助中心**（静态 FAQ + 工单外链，可先独立上线，保持 `4+`）与 **真实社区**（仅在具备内容审核、举报拉黑、反垃圾能力后启用，避免影响 App Store 审核） | 内容审核机制与运营人力到位 |
| **X20** | 留学生活 | 已有 `scenario`/`assist` 实用语料 | 扩展为离线优先的结构化「俄区留学场景包」（租房、办卡、就医、校园、签证词汇与清单），通过 `backend/scripts/content_factory_audit.mjs` 统一质量门禁，不依赖高成本实时服务 | 语料人工校对与重音标注验收 |
| **X21** | 内容与商业边界 | 零内购、零广告、严格 Wiktionary/原创授权 | 若引入订阅/买断，采用 StoreKit 2 本机验签 + 清晰划分「基础查词/复习永久免费」与「专项题库/高级同步增值」，严禁无授权抓取版权真题、影视或新闻源 | 法务/版权授权确认、StoreKit 2 沙盒验证 |
| **X22** | 三产品协同（`+ecosystem`） | `PangyiDeepLink` 白名单解析已就绪 | 统一跨产品 `URL Scheme / Universal Links` 与共享词库/进度交换格式（版本化 JSON `schemaVersion`），支持旁译 iOS、Web 端与辅助工具无缝跳转且单向容错降级 | 明确另两款产品的包名、域名与共享 Schema 版本 |
| **X23** | 产品验证 | 本机匿名耗时统计（`AnonymousDiagnosticsRecorder`） | 坚持**无个体追踪的聚合遥测**（仅在用户显式同意后上报匿名错误率/延迟分位数），结合 TestFlight 灰度与崩溃日志闭环验证留存与翻译成功率 | 隐私政策更新与用户显式开关 |
| **X24** | 可维护性与运营 | `ios.yml` 分套件 CI + `contract_r04` + `x08_ux_audit` + `quality_x15` | 建立三层运维体系：内容热更版本化（Worker 静态资源 + ETag）、配额熔断自动化（`TRANSLATE_ENABLED` 与分路由限流告警）、以及发布前自动校验清单（`docs/RELEASE_CHECKLIST.md`） | 生产 Cloudflare 监控告警与发布负责人审批流 |

## 3. 12 个 P3 入口的演进策略

- **近期低成本可演进（无需自建重后端）**：
  - `widgets`：补建原生 WidgetKit Extension target，直接读取 `StudyRecordsEngine.widgetSnapshotKey`（通过 App Group 共享）。
  - `pastPapers` / `dialects` / `slavic` / `videos` / `podcasts`：通过 `X14/X15` 内容工厂持续扩充原创/合规授权语料，保持零侵权风险与清晰标签。
  - `simultaneous`：继续基于系统离线 `SFSpeechRecognizer` 优化断句与低延迟展示，不引入昂贵云 ASR。
- **中期依赖架构决策与预算**：
  - `sync`：优先采用 **CloudKit Private DB**（零服务器运维、符合苹果隐私最佳实践）。
  - `aiTranslate` / `dialogue`：在现有配额保护上增加独立限流与预算池，避免冲击基础翻译。
- **远期依赖合规与审核体系**：
  - `ranking` / `teams`：在具备实名/举报/内容风控前，继续保持诚实的本机挑战与离线备份模式。

## 4. 建议推进顺序（待 P1/P2 CI 与真机闭环后启动）

1. **阶段 A（零后端风险）**：`widgets`（WidgetKit Extension） + `X20`（留学生活场景包） + `X24`（内容版本化与 ETag 缓存）。
2. **阶段 B（苹果生态原生同步）**：`X17` / `sync`（CloudKit Private DB） + `X22`（三产品 Universal Links 与统一 JSON 交换协议）。
3. **阶段 C（商业化与强合规模块）**：`X21`（StoreKit 2 边界） -> `X18`（教师作业包） -> `X19`（受控社区，视审核与运营条件决定）。
