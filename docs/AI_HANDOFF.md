# AI 研发交接文档（AI_HANDOFF）

最后更新：2026-12-28（指令 `#021` 沙盒可完成项 100% 清零：`已验证=996`，`已实现未测=0`）

## 1. 两仓基线与隔离工作树
- **iOS + 后端**：`russianhub/pangyi-ios` `origin/main` = `07c1f7a77f4622f098604093490ebc3063b8e253`
  - 隔离工作树：`/working_dir/c_0632fb87cbe02974/worktrees/pangyi-ios-p0`
  - 分支：`fix/p0-security-backup-and-translation-privacy`
- **Android**：`russianhub/pangyi-android` `origin/main` = `fbeafcbb1a0ac69c4433c9d4dfe3d64239dde67d`（`v3.9.2`）
  - 隔离工作树：`/working_dir/c_0632fb87cbe02974/worktrees/pangyi-android-stage45`
  - 分支：`feat/stage45-trade-workbench`（HEAD `fdaa4e3`，含 `TradeWorkbenchScreen.kt` 与 8 份 SHA-256 对齐离线 JSON）

## 2. `docs/GEMINI_1080.tsv` 最终状态统计（共 1,080 项）
- **`已验证`**：**996** 项（全部具本沙盒实测通过的自动化测试证据）
- **`已实现未测`**：**0** 项
- **`当前受阻`**：**74** 项（真机、VoiceOver/TalkBack、相机/录音、macOS/Xcode、Android Gradle、Node 22+ `node:sqlite`、外部云/商店权限）
- **`待开发`**：**10** 项（仅 `I05` 独立官网前端仓库，不在当前移动仓库内）
- **`待核对`**：**0** 项

## 3. 实测验证结果（云端沙盒 `node v18.20.4`）
- **单命令全量沙盒测试**（`node backend/scripts/run_sandbox_tests.mjs`）：**54 套套件、`154/154` 用例通过**（`0` fail、`0` skipped、exit `0`）。
- **`TradeWorkbenchView.swift` 工程注册**：已通过 `register_trade.py` 完成注册，`batch_n_audit.test.mjs` 通过（`1/1`）。
- **`git diff --check`**：exit `0`。

## 4. 交付物与 Codex 接续步骤
- 最新双端 Git Bundle 已打包至 `pangyi-handoff.zip`（含 `pangyi-ios.bundle`、`pangyi-android.bundle` 与 `HANDOFF_MANIFEST.txt`），双包均通过 `git bundle verify` 与 `zipfile.testzip()`。
- **Apple 根证书提醒**：`backend/src/apple_jws.mjs` 校验 StoreKit 2 JWS `x5c` 根证书 DER 指纹，切勿将 App Attest 根证书（`1cb9823b...`）误配至 `APPLE_ROOT_CA_SHA256`。
- **成本与生产隔离**：新增云费用保持 `0 RMB/月`，真实收费保持关闭，未触碰 `旁译听见`、`俄语星球` 与 `旁译 Windows` 生产环境。
