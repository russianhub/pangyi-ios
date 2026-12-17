# 当前阻塞与待决策清单（2026-12-17）

> 注：PR #10（`gemini/integration-174` -> `main`）已合入（merge SHA `931ea93`），PR #11（`gemini/p1-ux-diag` -> `main`）已合入（merge SHA `6a252ee`）。`a7af390` 在 GitHub Actions `macos-15` / Xcode 26.2（[run 49929920600](https://github.com/russianhub/pangyi-ios/actions/runs/49929920600)）全量绿灯通过（后端 `36/36`、形态学 `15/15`、`swift test` `164/164`、`PangyiUITests` `21/21`）；PR #11 `0765a69` 在 [run 49943690478](https://github.com/russianhub/pangyi-ios/actions/runs/49943690478) 后端 `36/36`、形态学 `15/15`、`swift test` `167/167` 全过，UI 跑完 `17/21`（`0` 失败）后触发 55 分钟超时。

1. **当前分支推送与 `ui_suite=smoke` 实测（X03 / CI 拆分）**
   - 本地分支 `gemini/ci-split-x03` 已完成 `.github/workflows/ios.yml` UI 测试拆分（`all` / `smoke` / `entries`）及 `X03` 检索键规范化接入（`RussianTextProcessor.normalizedSearchKey(for:)` + `App/LearningHub.swift`）。
   - 等待下午提供 GitHub 访问令牌后推送、创建 Draft PR 并触发 `ui_suite=smoke` 校验单测及核心 UI 用例。

2. **Release 归档包体解包验证（G07）**
   - 代码层面已将 `OfflineCourseFallbackProtocol` 限定在 `#if DEBUG`，并在 `Pangyi.xcodeproj/project.pbxproj` 的 `AppConfigRelease` 配置了 `EXCLUDED_SOURCE_FILE_NAMES = "OfflineData/*.json"`。
   - 待在 macOS / Xcode 签名构建一次 `Release` 配置并检查 `.app` 包体确认不含 11 份 `OfflineData/*.json`。

3. **真机与在线生产环境验证（G04 / G05 / G09 / X05）**
   - 当前环境无实体 iOS 真机与 Cloudflare 生产凭证：真实翻译模型延迟与 Neurons 占用、Wi-Fi/蜂窝网冷热请求分段耗时、真机语音/权限/VoiceOver 与重装持久化回归需在真机签名环境完成。
