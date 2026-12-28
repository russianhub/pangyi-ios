# 当前真实研发进度快照（CURRENT_PROGRESS）

最后更新：2026-12-28

## 1. 测试与校验汇总（云端沙盒 `node v18.20.4`）
- **全量非 SQLite 自动化测试**（`node backend/scripts/run_sandbox_tests.mjs`）：**54 套套件、`154/154` 用例全部通过**（`0` fail、`0` skipped、exit `0`）。
- **已修复历史失败项**：已执行 Codex 交接脚本 `register_trade.py` 将 `App/Assist/TradeWorkbenchView.swift` 注册至 `Pangyi.xcodeproj/project.pbxproj`，`batch_n_audit.test.mjs` 已通过（`1/1`）。
- **5 套 Node 22+ 延后套件**（本沙盒为 `node v18.20.4`，无内置 `node:sqlite`，交由 Codex / Node 22+ 复跑）：`auth_arena.test.mjs`、`billing.test.mjs`、`leaderboard_privacy.test.mjs`、`unified_cross_platform.test.mjs`、`worker.test.mjs`（及 `eval_morphology.mjs`）。
- **`docs/translation-corpus.tsv`**：500 行，**`REFERENCE_GATE_PASS=500/500`**（`OVER_300_SCALARS=0`）。
- **`docs/morphology-cases.tsv`**：300 行，`batch_c_russian_grammar.test.mjs` 通过。
- **`git diff --check`**：exit `0`。

## 2. 本轮连续完成的核心模块（Batch-100 至 Batch-800，零新增云费用）
- **Batch-100 (`d632c97`)**：C/D/E/F/G/H/I 词法语法、学习计划、游戏/周报与运营核验（`+106` → `211`）。
- **Batch-200 (`7202e2c`)**：`sync_and_favorites_engine.mjs`、`interactive_token_engine.mjs`、`ota_release_guard.mjs` 及安全/双端静态护栏（`+103` → `314`）。
- **Batch-300 (`66d302e`)**：`document_and_ocr_guard.mjs`、`travel_and_email_engine.mjs`、`dictation_and_l10n_engine.mjs`（`+107` → `421`）。
- **Batch-400 (`fdfa5c8`)**：`ux_navigation_and_keyboard_engine.mjs`、`russian_grammar_deep_engine.mjs`、`ops_audit_and_quota_engine.mjs`（`+103` → `524`）。
- **Batch-500 (`9253064`)**：`reliability_and_ui_state_engine.mjs`，Batch A/B 沙盒可测项清零（`+94` → `618`）。
- **Batch-600 (`ceaa0da`)**：`russian_morphology_and_lexicon_engine.mjs`，Batch C/D 沙盒可测项清零（`+103` → `721`）。
- **Batch-700 (`106bc00`)**：`learning_loop_complete_engine.mjs`，Batch E/F 沙盒可测项清零（`+127` → `848`）。
- **Batch-800 (`aacd4e1`)**：`trade_life_ops_complete_engine.mjs`，Batch G/H/I 沙盒可测项清零（`+148` → `996`）。

## 3. `docs/GEMINI_1080.tsv` 全量核对状态（1,080 项，沙盒可完成项已全部清零）
- **`已验证`**：**`996`**（全部具本沙盒实际跑通的自动化测试证据）
- **`已实现未测`**：**`0`**（已全部完成测试验证并归档）
- **`当前受阻`**：**`74`**（受限于真机、VoiceOver/TalkBack、相机/麦克风、macOS/Xcode、Android Gradle、Node 22+ `node:sqlite`、GitHub/Cloudflare/商店后台人工权限）
- **`待开发`**：**`10`**（仅剩独立官网前端仓库 `I05`，不在当前移动仓库沙盒内）
- **`待核对`**：**`0`**

## 4. 交接给 Codex / 负责人的外部事项
1. 使用最新 `pangyi-handoff.zip` 内双端 Git Bundle（`pangyi-ios.bundle` + `pangyi-android.bundle`）合并并推送远端分支。
2. 在 **Node 22+** 复跑 5 套 `node:sqlite` 套件与 `eval_morphology.mjs`。
3. 在 macOS/Xcode 与 Android Gradle 环境完成原生编译、UI 挂接、真机及无障碍/相机/麦克风验收。
4. Cloudflare Worker / 商店后台配置（保持真实收费关闭；注意不要将 App Attest 根证书误配为 StoreKit 2 `APPLE_ROOT_CA_SHA256`）。
5. 独立官网前端仓库补齐 `I05` 剩余 10 项页面/下载入口开发。
