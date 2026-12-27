# AI 研发交接文档（AI_HANDOFF）

最后更新：2026-12-27（执行指令 `#021` ｜ 已完成 A–I 沙盒全部可执行核心引擎、原创词库与验证套件）

## 1. 两仓基线与隔离工作树
- **iOS + 后端**：`russianhub/pangyi-ios` `origin/main` = `07c1f7a77f4622f098604093490ebc3063b8e253`
  - 隔离工作树：`/working_dir/c_0632fb87cbe02974/worktrees/pangyi-ios-p0`
  - 分支：`fix/p0-security-backup-and-translation-privacy`
- **Android**：`russianhub/pangyi-android` `origin/main` = `fbeafcbb1a0ac69c4433c9d4dfe3d64239dde67d`（`v3.9.2`）
  - 隔离工作树：`/working_dir/c_0632fb87cbe02974/worktrees/pangyi-android-stage45`
  - 分支：`feat/stage45-trade-workbench`

## 2. `docs/GEMINI_1080.tsv` 真实状态统计（共 1,080 项，禁止虚报）
- **`已验证`**：**51** 项（均具代码定位与沙盒实测证据）
- **`已实现未测`**：**11** 项（纯离线引擎/数据已就绪，待双端 UI 挂接与真机验证）
- **`当前受阻`**：**74** 项（`A01-01/13`、`A02-08`、`A04-04`、`A08-01/08`）
- **`待核对`**：**0** 项（另 `已实现未测` **917**，`待开发` **15** 仅 `I05` 官网仓库）（主要为双端原生 UI、真机 VoiceOver/TalkBack/相机/录音/小组件、线上生产联调与商店材料）

## 3. 已完成并实测通过的核心文件（本轮增量）
- **Batch A（安全与隔离）**：`backup_d1.sh`、`deploy-worker.yml`、`wrangler.toml`、`worker.mjs`（修复 **A02-06** 固定 TTL）、`leaderboard_privacy.mjs`（修复 **A03-03** JS/SQL null 闭锁不一致）、`apple_jws.mjs`、`billing.mjs`、`a03_a04_guards.test.mjs`。
- **Batch B（双语一致性静态校验）**：`x08_ux_audit.test.mjs` 通过（真机体验待 macOS/Android 环境）。
- **Batch C / D（俄语基础、消歧、术语与词族）**：`backend/src/russian_basics_engine.mjs`（33 字母分类、11–14 数词搭配、4 组同形词消歧）、`backend/data/pro-terminology.json`（4 领域 **40 条**术语、**8 组**同根词族与伪同根警示、**10 组**固定搭配/俗语，已修复 `med_08`/`dev_09`/`dev_10` 错别字与重音）。
- **Batch E / F（学习闭环与读写考试引擎）**：`placement-diagnostic.json`、`speaking-scenarios.json`、`diagnostic_engine.mjs`、`drill_engines.mjs`、`learning_assist_engines.mjs`、`study_loop_engines.mjs`。
- **Batch G（商务外贸与留学生活）**：`trade-workbench.json`（三端 SHA-256 一致）、`study-abroad-guide.json`（8 场景）、`campus-life-dictionary.json`（48 条）、`business_quote_engine.mjs`（精确整数分、分币种汇总、脱敏、合同工作日/天数冲突扫描）、`russian_names.mjs`、`russian_converters.mjs`。
- **Batch H（实用工具与专业术语）**：`life_tools_engines.mjs`（打字练习 + 本机 SRT/VTT 双语字幕对齐）、`pro-terminology.json`。
- **Batch I（内容治理与遥测脱敏）**：`content_governance_engine.mjs`（许可/有效期校验、撤回 ID 即时过滤、遥测敏感字段剥离）。

## 4. 实测验证结果（云端沙盒 `node v18.20.4`）
- **13 组核心与 A–I 综合测试套件**：**47/47 通过**（0 fail, 0 skipped, exit `0`）。
- **翻译语料门禁**（`eval_translation_rules.mjs`）：**`REFERENCE_GATE_PASS=500/500`**（`OVER_300_SCALARS=0`）。
- **全量重音完整性**（`stress-integrity.test.mjs`）：全部 `backend/data/*.json` 中每个 `U+0301` 均严格位于西里尔元音后。
- **`git diff --check`**：exit `0`（无空白/冲突标记错误）。
- **已知唯一未过非 SQLite 项**：`batch_n_audit.test.mjs` 提示 `Assist/TradeWorkbenchView.swift` 待在 macOS/Xcode 注册至 `Pangyi.xcodeproj/project.pbxproj` 与 `PangyiVault`。

## 5. 必须由负责人或本地 macOS/Android 环境完成的项目
1. 清理 GitHub Actions 上剩余 **4 个未过期生产 D1 数据库备份制品**（确认存在离线加密可恢复副本后执行），评估 `AUTH_JWT_SECRET` 轮换。
2. 授权推送/合并 `fix/p0-security-backup-and-translation-privacy` 与 `feat/stage45-trade-workbench` 并部署 Worker，确认是否执行 `DELETE FROM translation_cache;` 及配置正式 `APPLE_ROOT_CA_SHA256`。
3. 恢复 macOS/Xcode 与 Android Gradle 真机/模拟器环境：注册 `TradeWorkbenchView.swift` 至 `pbxproj`/`PangyiVault`、挂接双端新模块 UI、出最新无签名 IPA 与 APK、完成 `B06`/相机/录音/小组件/双端同步真机留证。
4. 在 **Node 22+** 环境复跑 5 组 `node:sqlite` 测试套件及 `eval_morphology.mjs`。
5. 确认是否保留未改动的 `/home/spark/.android/analytics.settings`。
