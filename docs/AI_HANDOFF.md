# 双 AI 联合开发交接记录（Codex + Gemini 4 Neon）

## 协作角色与省额度约定
- **Gemini 4 Neon**：负责独立工程审查、UI/UX 组件编写、俄语语言引擎、翻译质量评测、接口契约与项目文档产出（输出完整可覆盖源码）。
- **OpenAI Codex**：负责 GitHub 仓库分支管理、落盘集成、Xcode 无签名构建与自动化测试验收（精简输出真实结果）。

## 交接里程碑流水
- **[2026-12-09] Handoff #001 ~ #002**：锁定基线 `20c3518`（25 文件），打通公开仓库 `russianhub/pangyi-ios` 与 `macos-15` Xcode 26.2 无签名编译链路；完成 `GEM-006` 俄语分词与重音处理器 `RussianTextProcessor.swift`（单测 11/11 通过，含非俄语西里尔字母 `ї` 边界隔离）。
- **[2026-12-09] Handoff #003 ~ #006**：完成全部 25 个基线文件的独立审查（`GEM-001`）；修复模拟器冷启动超时与语言选择器无障碍标识（`PangyiUITests` 1/1 通过）；完成句内俄语点词组件 `RussianInteractiveText.swift` 与半屏词解弹窗 `WordLookupSheet.swift` 集成并验证 iOS 构建通过（`gemini/inline-word-lookup@ea52cca`）。
- **[2026-12-10] Handoff #007 ~ #008**：合并 `gemini/inline-word-lookup@ea52cca` 至 `main`；升级查词自动剥离 `U+0301` 重音符号、修复 `API.swift` 多级路径拼接，并建立 `docs/API_CONTRACT.md`、`docs/COST_CONTROL.md`、`docs/DATA_LICENSES.md` 与 `docs/AI_HANDOFF.md`。

- **[2026-12-10] Handoff #009 ~ #011**：
  - 合入 `gemini/core-polish-and-docs@656280d`（`swift test` 12/12）；构建并验证 Cloudflare Worker 俄语词典与上下文消歧后端 `gemini/ru-dictionary-worker@eb0e4ac`（`node --test` 4/4 通过，覆盖 `к врачу` 及 `стали / пила / замок / окна` 歧义，保持 `TRANSLATE_ENABLED=false` 零费用熔断）并合入 `main`。
  - 实现并验证阶段五生词与原句收藏、每日间隔复习卡片及会话内存历史 `gemini/favorites-and-review@3b0644b`（`macos-15` 无签名构建通过，`swift test` 15/15 通过，`PangyiUITests` 1/1 通过），并合入 `main`。
  - 建立语料与消歧自动化评测工具 `backend/scripts/eval_morphology.mjs` 与 `backend/scripts/eval_translation_rules.mjs`。
- **[2026-12-16] Handoff #012（`gemini/integration-174`）**：完成 `G01-G09` 代码修复与审计（`APIClient.makeSecureSession`、`stableIDHash`、`LocalBackupBundle.decodeValidated`、`#if DEBUG` 在线边界隔离、62 入口与 15 条 Worker 路由核查），`swift test` 164/164 与后端 36/36 + 15/15 全过，UI 测试 20/21 通过（剩余 1 项修复已提交至 `7ad07bf`，等待 `macos-15` runner 队列复跑；Draft PR #10 待授权合并）。
- **[2026-12-16] Handoff #013（`gemini/integration-174` @ `a7af390`）**：全量 CI 绿灯通过（[run 49929920600](https://github.com/russianhub/pangyi-ios/actions/runs/49929920600)：无签名构建通过、后端 `36/36`、形态学 `15/15`、`swift test` `164/164`、`PangyiUITests` `21/21`、截图产物已上传）；新增 `App/PrivacyInfo.xcprivacy`、`AppConfigRelease` `EXCLUDED_SOURCE_FILE_NAMES` 及 `docs/CAPABILITY_MATRIX.md`；Draft PR #10 待负责人授权合并。
- **[2026-12-16] Handoff #014（PR #10 & #11 合入 `main`）**：PR #10 合并至 `main`（`931ea93`）；完成 `X04`/`X05`（`TranslationInputCheck` 与 `AnonymousDiagnosticsRecorder`）并通过 `swift test 167/167`（[run 49943690478](https://github.com/russianhub/pangyi-ios/actions/runs/49943690478)），PR #11 合并至 `main`（`6a252ee`）。
- **[2026-12-17] Handoff #015（PR #12 / #13 / #14 合入 `main` + `G07` 解包闭环）**：
  - PR #12（`e44cb16`）：`X01–X03`、`X06–X08`、`R04`、`R05` 与 `ios.yml` UI 套件拆分（[run 49976113267](https://github.com/russianhub/pangyi-ios/actions/runs/49976113267) 全绿）。
  - PR #13（`f6bec13`）：P2 `X09–X16` 核心与质量门禁 + `docs/P3_ARCHITECTURE_PLAN.md`（[run 49981947781](https://github.com/russianhub/pangyi-ios/actions/runs/49981947781) `smoke 11/11` + 主干 [run 49991617995](https://github.com/russianhub/pangyi-ios/actions/runs/49991617995) `entries 10/10` 全绿）。
  - PR #14（`79dc83c`）：CI 模拟器预热与冷启动重试加固；解包 [run 49999519084](https://github.com/russianhub/pangyi-ios/actions/runs/49999519084) 的 `Pangyi.ipa`（SHA256 `d9a82911057ff75a36a7ce510b24392f41c02c579d0dd287c16b8b9a4f8b9546`），确认 `0` 个 `.json` 且包含 `PrivacyInfo.xcprivacy`。
