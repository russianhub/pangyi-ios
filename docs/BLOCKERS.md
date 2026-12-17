# 当前阻塞与待决策清单（2026-12-16）

> 注：`gemini/integration-174` @ `a7af390` 已在 GitHub Actions `macos-15` / Xcode 26.2（[run 49929920600](https://github.com/russianhub/pangyi-ios/actions/runs/49929920600)）全量绿灯通过（后端 `36/36`、形态学 `15/15`、`swift test` `164/164`、`PangyiUITests` `21/21`、截图产物已上传）。当前已无编译、单测或模拟器 UI 测试阻塞。

1. **PR #10 合入授权（G10）**
   - Draft PR #10（`gemini/integration-174` -> `main`）已包含完整集成修复与全绿 CI 证据，遵循安全边界未自动合并，等待项目负责人明确批准后再执行合并。

2. **Release 归档包体解包验证（G07）**
   - 代码层面已将 `OfflineCourseFallbackProtocol` 限定在 `#if DEBUG`，并在 `Pangyi.xcodeproj/project.pbxproj` 的 `AppConfigRelease` 配置了 `EXCLUDED_SOURCE_FILE_NAMES = "OfflineData/*.json"`。
   - 待在 macOS / Xcode 签名构建一次 `Release` 配置并检查 `.app` 包体确认不含 11 份 `OfflineData/*.json`。

3. **真机与在线生产环境验证（G04 / G05 / G09 / X05）**
   - 当前环境无实体 iOS 真机与 Cloudflare 生产凭证：真实翻译模型延迟与 Neurons 占用、Wi-Fi/蜂窝网冷热请求分段耗时、真机语音/权限/VoiceOver 与重装持久化回归需在真机签名环境完成。
