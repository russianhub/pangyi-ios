# 当前真实研发进度快照（CURRENT_PROGRESS）

最后更新：2026-12-27

## 1. 测试与校验汇总（云端沙盒 `node v18.20.4`）
- **15 组核心/内容/运营测试套件**：**`55/55` 通过**（`0` fail、`0` skipped，含 `stage75_86_95_ops.test.mjs` `5/5`）。
- **`H06` 教材离线检索与引用测试**：`backend/tests/h06_textbook_rag.test.mjs` **`5/5` 通过**。
- **11 套既有课程/工具测试套件**（`assist-course`、`batch_f_tools`、`batch_g_studyloop`、`batch_h_tools`、`exams-course`、`lexicon-extensions`、`listening-course`、`morphology-course`、`reading-course`、`resources-samples`、`speaking-course`）：**`16/16` 通过**（与 `H06` 同批共 `20/20` 通过）。
- **7 套可靠性/记录/契约/质量/UX 审计套件**（`batch_a_reliability`、`batch_l_records`、`batch_m_community`、`contract_r04`、`open_lexicon_pack`、`quality_x15`、`x08_ux_audit`）：**`19/19` 通过**。
- **Stage 96–98 静态审计**：
  - `backend/src/*.mjs` 中 `TODO` / `FIXME` / `HACK` / `PLACEHOLDER` / `XXX` 命中：**`0`**。
  - `backend/data/*.json` 共 **19 个文件**，总计 **`854,734 B`（`834.7 KB`）**。
  - Android `app/src/main/assets/offline_data/` SHA-256 对齐：**11 份 `OK`**，另有 **8 份**历史课程/词库 JSON 仅存在于 `backend/data/`。
- **`docs/translation-corpus.tsv`**：500 行，**`REFERENCE_GATE_PASS=500/500`**（`OVER_300_SCALARS=0`）。
- **`docs/morphology-cases.tsv`**：300 行，重音与 `form` 严格匹配。
- **`git diff --check`**：exit `0`。
- **已知唯一非 SQLite 失败项**：`batch_n_audit.test.mjs` 提示 `Assist/TradeWorkbenchView.swift` 待在 macOS/Xcode 注册至 `project.pbxproj` 与 `PangyiVault`。

## 2. 本阶段新增核心后端/离线模块（零新增云费用）
- `backend/src/content_governance_engine.mjs`（Stage 75）：semver 比较、修订记录审批/撤回校验、纠错工单 PII 脱敏与优先级分诊、安全回滚规划、撤回影响面预检。
- `backend/src/entitlement_ops_engine.mjs`（Stage 86–95 就绪）：服务端时间 fail-closed 档位解析、跨端权益仲裁、兑换码批量生成（上限 500/批，基于 `globalThis.crypto.getRandomValues`）与幂等状态机、管理审计脱敏、账号注销级联覆盖校验。真实收费保持关闭。
- `backend/src/textbook_rag_engine.mjs`（`H06`）：强制授权门禁分块索引、`sections` 范围筛选、西里尔/`ё→е`/中文检索、完整例句提取、引文与解释分离、提示注入字句隔离标记、切书清空临时上下文、旧版本引用过期标记、按 `docId` 即时清除。

## 3. `docs/GEMINI_1080.tsv` 全量核对状态（1,080 项，`待核对` 已清零）
- **`已验证`**：**`74`**（全部有本沙盒实际跑通的自动化测试证据）
- **`已实现未测`**：**`917`**（每项已记录真实 Swift / Kotlin / `backend/` 路径，待补专项单测或编译核验）
- **`当前受阻`**：**`74`**（受限于真机、VoiceOver/TalkBack、相机/麦克风、macOS/Xcode、Android Gradle、Node 22+ `node:sqlite`、GitHub Actions 历史备份制品及 Cloudflare/商店后台人工权限）
- **`待开发`**：**`15`**（仅剩独立官网前端仓库 `I05`，不在当前移动仓库沙盒内）
- **`待核对`**：**`0`**

## 4. 外部/负责人阻塞项
1. GitHub Actions 剩余 **4 个未过期生产 D1 备份制品**待确认离机加密备份后人工删除（`A01-01/13`），并评估 `AUTH_JWT_SECRET` 轮换。
2. 推送/合并隔离分支、部署 Worker（`TRANSLATE_CACHE_ENABLED="false"`）、确认 `DELETE FROM translation_cache;`、`pangyi-ru-dict-dev` 真实 ID 及 `APPLE_ROOT_CA_SHA256` 配置。
3. macOS/Xcode 与 Android Gradle 环境：注册 `Assist/TradeWorkbenchView.swift`、挂接新模块 UI、出最新 IPA/APK 与真机验收。
4. 在 **Node 22+** 复跑 5 组 `node:sqlite` 测试套件与 `eval_morphology.mjs`。
5. 确认是否保留未改动的 `/home/spark/.android/analytics.settings`。
