# 当前阻塞与待决策清单（2026-12-16）

1. **GitHub Actions `macos-15` 公共 Runner 队列排队超时**
   - 现状：在提交 `30cb9ac`（run `49802858781`）上，164/164 Swift 核心单测与 20/21 UI 测试均通过，仅 `testRounds130To174HubEntriesOpenInOrder` 因 `GrammarHomeView` 在 UI 测试中读取跨用例残留的 `lastVisitedLesson` 自动跳转而失败。
   - 修复：`7ad07bf` 已在 `App/Grammar/GrammarHomeView.swift` 禁止 `PANGYI_UI_TEST_MODE=1` 下自动跳转并优化返回等待。
   - 阻塞：随后触发的 `49812365970` 与 `49816351238` 均因 GitHub 公共 `macos-15` runner 队列等待超过 15 分钟被系统自动取消，已重新触发 `49821110550` 等待执行。

2. **Release 包体与 `offline-fallback.test.mjs` 的策略冲突（G07）**
   - 现状：`7ad07bf` 已将 `OfflineCourseFallbackProtocol` 限定在 `#if DEBUG` 内，Release 构建不再拦截请求回退本地课程。
   - 冲突：`backend/tests/offline-fallback.test.mjs` 强断言 `Pangyi.xcodeproj/project.pbxproj` 必须包含 `App/OfflineData/` 下全部 11 份 JSON，因此当前未从 `Copy Bundle Resources` 中删除这 11 份文件，需项目负责人确认是保留测试还是从 Release 目标中剔除并同步修改该测试。

3. **缺少 `PrivacyInfo.xcprivacy` 隐私清单（G08）**
   - 现状：代码审计确认客户端使用 `UserDefaults.standard`（学习进度、错题、打卡等本地状态）与仅写入 `UIPasteboard.general.string`（无剪贴板读取）、`AVSpeechSynthesizer` 本机语音合成；后端 `worker.mjs` 仅在 D1 `daily_usage` 表记录每日计数，不存储用户查询或译文原文。
   - 缺口：仓库尚未包含 `PrivacyInfo.xcprivacy`，上架前需补充 `NSPrivacyAccessedAPICategoryUserDefaults`（原因 `CA92.1`）。

4. **PR #10 合入授权与真机/在线环境缺口（G10）**
   - Draft PR #10（`gemini/integration-174` -> `main`）未获授权前严禁合并。
   - 当前环境无真实 iOS 真机、无 Cloudflare 生产密钥，真实翻译模型延迟/Neurons 实测与真机语音/权限回归需在真机签名环境完成。
