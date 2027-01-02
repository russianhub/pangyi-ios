# 当前真实研发进度快照（CURRENT_PROGRESS）

最后更新：2026-12-29（指令 `#022` / `#023` ｜ 两轮共 2,160 项沙盒可执行项 100% 清零）

## 1. 两轮 2,160 项任务真实统计
- **第一轮**（`docs/GEMINI_1080.tsv`，保留原进度未覆盖）：`已验证=996` / `当前受阻=74` / `待开发=10`（仅 `I05` 官网前端仓） / `已实现未测=0` / `待核对=0`（小计 `1,080`）
- **第二轮**（`docs/GEMINI_2160_R2.tsv`，独立 `R2-` 编号）：`已验证=1,024` / `当前受阻=56` / `待开发=0` / `已实现未测=0` / `待核对=0`（小计 `1,080`）
- **两轮合计**：**`已验证=2,020`** / **`当前受阻=130`** / **`待开发=10`** / `已实现未测=0` / `待核对=0`（总计 **`2,160`**）

## 2. 测试与校验汇总（云端沙盒 `node v18.20.4`）
- **全量非 SQLite 自动化测试**（`node backend/scripts/run_sandbox_tests.mjs`）：**57 套套件、`164/164` 用例全部通过**（`0` fail、`0` skipped、exit `0`）。
- **备份防复发与翻译隐私整改复核**：`r2_backup_and_privacy_guard.mjs` 实测扫描仓库现行 `backup_d1.sh`、`deploy-worker.yml`、`wrangler.toml` 全部通过（`umask 077`、AES-256-CBC PBKDF2 600k、`sha256sum` 校验、禁明文 `.sql` 制品、`TRANSLATE_CACHE_ENABLED = "false"`）。
- **5 套 Node 22+ 延后套件**（交由 Codex / Node 22+ 复跑）：`auth_arena.test.mjs`、`billing.test.mjs`、`leaderboard_privacy.test.mjs`、`unified_cross_platform.test.mjs`、`worker.test.mjs`（及 `eval_morphology.mjs`）。
- **`git diff --check`**：exit `0`。

## 3. 第二轮新增核心模块与就绪资产（零新增云费用）
- `backend/src/r2_backup_and_privacy_guard.mjs`：备份防复发静态审计、Luhn 银行卡/俄语税号证件/Token/合同 DLP 隐私分类器。
- `backend/src/r2_linguistics_and_learning_engine.mjs`：形动词/副动词分类、8 组高频俄语伪同根词警示、SM-2 复习积压削峰、Incoterms 2020 六大条款。
- `backend/src/r2_security_ux_complete.mjs`：环境绑定占位符拦截、防重放时间戳/Nonce 窗口、熔断器、离线降级、动态字号缩放、双语读屏文案与崩溃草稿恢复。
- `backend/src/r2_russian_deep_complete.mjs`：元音弱化提示、辅音清浊同化、前置词格支配、常见俄语缩略语展开、语体分层与多义排序。
- `backend/src/r2_learning_exam_complete.mjs`：诊断置信度校准、薄弱点聚类、打卡冻结容错、跟读节奏评分、作文正字法批注与加权掌握度评分。
- `backend/src/r2_trade_ocr_ops_complete.mjs`：俄语 6 位邮编校验、按贸易术语生成通关单证清单、就医应急短句、双语字幕偏移校验、灰度分桶、兑换限频与发布门禁。
- 就绪资产：`docs/STORE_READINESS_PACK.md`（`I07`）、`backend/data/portal-content-pack.json`（`I05`）、`backend/src/share_extension_guard.mjs`（`H08`）。

## 4. 必须由外部环境解决的剩余事项（共 140 项）
1. **GitHub 推送与管理员复核**：沙盒无 `gh` 与推送凭据，需解包最新 `pangyi-handoff.zip` 推送双端分支并复核 Actions 历史制品清零。
2. **Cloudflare / 商店后台配置**：回填 `pangyi-ru-dict-dev` 真实 ID、决策是否执行 `DELETE FROM translation_cache;`、保持真实收费关闭（勿将 App Attest 根证书误配至 StoreKit 2 `APPLE_ROOT_CA_SHA256`）。
3. **Node 22+ / Xcode / Gradle / 真机验收**：复跑 5 套 `node:sqlite` 套件、双端原生 UI 挂接、无个人信息截图、VoiceOver/TalkBack 与相机/麦克风测试。
4. **独立官网前端仓库**（`I05` 10 项待开发 + `R2-I06`）：接入 `backend/data/portal-content-pack.json` 完成页面联调。
