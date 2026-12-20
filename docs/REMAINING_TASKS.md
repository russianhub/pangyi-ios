# 遗留事项与所需权限清单

最后更新：2026-12-20（联合开发指令 #001 & 强制交付指令 #002）

## 1. 已完成的 CI / 构建 / 线上联调实证

以下曾受限的项均已通过 GitHub Actions 与 Cloudflare 线上开发环境完成真实执行并验收通过：

1. **双仓库推送与 PR 开启**：
   - `russianhub/pangyi-ios` PR #43（`feat/unified-backend-cross-platform-sync`）
   - `russianhub/pangyi-android` PR #1（`feat/unified-backend-cross-platform-sync`）
2. **双端自动化测试与安装包产物**：
   - Worker Node 22 全量单测 + 词形评测门禁：PASS（Run `50598051811`）
   - iOS Unsigned IPA（63.19 MB，含 PYV2 加密词库与 210K/98K SQLite 词典）：PASS（Run `50596367457`）
   - Android CI（`testDebugUnitTest` + `assembleDebug`）：PASS（Run `50595873596`）
   - Android Flagship APK（76.61 MB，含 210K/98K SQLite 词典与单测）：PASS（Run `50596370139`）
3. **Dev 后端与隔离 D1 部署 + 真实双端 8 域同步验证**：
   - 隔离开发库 `pangyi-ru-dict-dev` 已创建、备份（Artifact `d1-backup-dev-50598051811`）并完成增量 Schema 迁移。
   - 线上 Dev Worker `https://pangyi-ios-api-dev.knm376870.workers.dev` 已部署，通过真实 `PY-HMAC-V1` 强校验、iOS 注册 / Android 同账号登录、学习心跳、共享排行榜、8 域 Sync v2（含幂等去重、409 冲突拦截与合并推送）及安全登出全链路验证。
4. **此前列出的功能优化项已全部补齐**：
   - **iOS 词书细粒度进度双向同步**：`WordBooksMemoryState` 各词书 `masteredWordIDs`/`reviewWordIDs` 已与 `CrossPlatformSyncV2.wordbookProgress` 完成双向导出/合并回填并新增单元测试。
   - **Android 离线俄语语音包检测与一键安装引导**：`RussianTtsManager` 新增 `RussianTtsAvailability` 实时检测，`SettingsScreen` 新增俄语语音状态展示、试听按钮与一键跳转系统 TTS 语音下载/设置入口。

## 2. 剩余需人工审批 / 外部平台配置项

| 权限 / 配置项 | 所属平台 | 用途 | 当前状态 |
|---|---|---|---|
| 生产环境 Worker 与 D1 上线批准 | GitHub Actions (`pangyi-ios`) | 确认后手动触发 `deploy-worker.yml -f environment=production`（自动强制备份 `pangyi-ru-dict` 后增量迁移并部署） | **等待负责人显式批准** |
| GitHub Environment `production` Required Reviewers | GitHub Settings (`pangyi-ios`) | 在仓库 Settings → Environments 为 `production` 配置必需审批人 | **建议上线前确认** |
| Cloudflare Worker Secret `AUTH_JWT_SECRET` | Cloudflare (`pangyi-ios-api-dev`, `pangyi-ios-api`) | 为开发环境与生产环境分别配置独立高强度随机 JWT 密钥（不入库） | **建议通过 `wrangler secret put` 配置** |
| 生产环境在线翻译开关审批 (`TRANSLATE_ENABLED`) | Cloudflare (`pangyi-ios-api`) | 核验 Workers AI 免费每日神经元额度与生产 D1 绑定后，决定是否将 `[env.production.vars]` 中 `TRANSLATE_ENABLED` 设为 `"true"` | **待负责人审批** |
| 双仓库 PR 合入 `main` | GitHub (`pangyi-ios#43`, `pangyi-android#1`) | Codex 或负责人完成最终独立验收后合并至主分支 | **待验收合入** |
