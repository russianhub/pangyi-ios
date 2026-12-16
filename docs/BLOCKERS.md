# 当前阻塞与待决策清单（2026-12-16）

1. **GitHub Actions `macos-15` 公共 Runner 队列排队超时**
   - 现状：在提交 `30cb9ac`（run `49802858781`）上，164/164 Swift 核心单测与 20/21 UI 测试均通过，仅 `testRounds130To174HubEntriesOpenInOrder` 因 `GrammarHomeView` 在 UI 测试中读取跨用例残留的 `lastVisitedLesson` 自动跳转而失败。
   - 修复：`7ad07bf` 已在 `App/Grammar/GrammarHomeView.swift` 禁止 `PANGYI_UI_TEST_MODE=1` 下自动跳转并优化返回等待；随后提交已补齐 `App/PrivacyInfo.xcprivacy` 与 Release `EXCLUDED_SOURCE_FILE_NAMES = "OfflineData/*.json"`。
   - 阻塞：`49812365970`、`49816351238` 因 GitHub 公共 `macos-15` runner 队列等待超 15 分钟被取消，`49821110550` 仍在排队中。待 runner 释放后即可完成最新提交的全量编译与 21/21 UI 回归。

2. **Release 包体排除验证（G07）**
   - 现状：`OfflineCourseFallbackProtocol` 已限定在 `#if DEBUG` 内，且 `Pangyi.xcodeproj/project.pbxproj` 的 `AppConfigRelease` 已配置 `EXCLUDED_SOURCE_FILE_NAMES = "OfflineData/*.json"`，兼顾 Debug/测试桩与 `backend/tests/offline-fallback.test.mjs` 通过。
   - 待验证：需在 macOS / Xcode 上执行一次 `Release` 配置构建并检查产物 `.app` 确认不含 11 份 `OfflineData/*.json`。

3. **PR #10 合入授权与真机/在线环境缺口（G10）**
   - Draft PR #10（`gemini/integration-174` -> `main`）未获明确授权前严禁合并。
   - 当前环境无真实 iOS 真机、无 Cloudflare 生产密钥，真实翻译模型延迟/Neurons 实测与真机语音/权限回归需在真机签名环境完成。
