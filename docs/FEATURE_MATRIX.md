# 旁译双端与后端功能矩阵（基于真实主干核验）

最后核验：2026-12-26（基线：`pangyi-ios` `origin/main` `07c1f7a` / `pangyi-android` `origin/main` `fbeafcb`；含当前本地安全分支 `fix/p0-security-backup-and-translation-privacy` 增量标注）

| 模块 | iOS (`07c1f7a`) | Android (`fbeafcb`) | 统一后端 (`07c1f7a` + 本地 P0 分支) | 真实状态 |
|---|---|---|---|---|
| **离线词典（210K+98K `lexicon-v2`）** | `SQLiteLexiconStore.swift` + 6 卡快捷查词坞（PR #45/#46） | `SQLiteLexiconStore.kt` + 词形与 6 卡快捷坞（PR #3） | 无（纯离线） | ✅ 双端对齐 |
| **系统级划词查词 / 桌面小组件** | App 内/剪贴板查词；无独立签名 Widget Target | `ProcessTextLookupActivity.kt` + `PangyiDailyWidgetProvider.kt` | 无 | ⚠️ Android 领先 |
| **在线翻译与配额漏斗** | `Translation.swift` + Pro 配额漏斗（PR #48/#50） | `TranslateCompareScreen.kt` + Pro 配额漏斗（PR #4） | `/v1/translate`（默认 10 免费 / 100 Pro / 300 全局） | ✅ 线上可用（缓存默认关） |
| **翻译缓存隐私治理（P0-5.2）** | 不落盘私有正文 | 不落盘私有正文 | 本地已默认关闭 `TRANSLATE_CACHE_ENABLED="false"`，新增敏感词/PII 旁路 + TTL + 行数上限 | 🟡 本地已修，待授权部署 |
| **数据库备份安全（P0-5.1）** | 不适用 | 不适用 | 本地已移除明文 SQL 制品上传，改为 `umask 077` + 可选 AES-256-CBC 加密 | 🟡 本地已修，待删 11 个历史制品 |
| **账号、西伯利亚站点排行与加油** | `AuthAccountViews.swift` + `StudyArenaViews.swift` + 金色 PRO Express 徽章（PR #49） | `AccountAndRankingScreen.kt` + PRO Express 徽章（PR #5） | `/v1/arena/*`、`/v1/auth/delete` | ✅ 已实现（真机待验） |
| **排行榜隐私整改（#003）** | 默认关闭，二次确认 | 默认关闭，二次确认 | `leaderboard_privacy.mjs` + `INNER JOIN users` fail-closed | ✅ 后端已修（真机待验） |
| **跨端云同步（Sync v2，8 大数据域）** | `CrossPlatformSyncV2.swift` | `CrossPlatformSyncBridge.kt` | `/v1/sync/*` | ✅ 双端已对齐 |
| **Pro 会员、兑换码、试用** | StoreKit 2 订阅/买断 + 7 天试用 CTA + 管理订阅链接（PR #47–#51） | Paywall + 智能粘贴兑换码 + 信任条 + ¥0.19/天锚点（PR #3–#6） | `/v1/billing/*`（原子兑换码防并发）；**本地新增 `apple_jws.mjs` 强制 ES256/x5c 验签** | 🟡 本地验签已修，待配根指纹 |
| **管理后台与运营接口** | 不适用 | 不适用 | `/v1/billing/admin/stats`、`codes`、`generate`、`revoke`、`grant`（PR #51） | ✅ 已合入 `07c1f7a` |
| **Android 应用内更新（OTA）** | 不适用（走 App Store） | 静态 Feed 检查器（`v3.9.2`，PR #7） | 静态 OTA Feed（PR #51） | ✅ 已实现 |
| **Stage 45 外贸商务助手** | 尚未在主干发现完整实现 | 尚未在主干发现完整实现 | 尚未在主干发现完整实现 | 🟡 待下一阶段开发 |
| **Anki / CSV 导出** | 已合入（PR #48） | 已合入（PR #4） | 无（纯本地） | ✅ 双端对齐 |
| **iOS 最新 IPA 打包** | 编译与模拟器测试通过 | 不适用 | 不适用 | ⚠️ GitHub 未分配 macOS 机器 |
