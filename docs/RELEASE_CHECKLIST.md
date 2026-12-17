# 旁译 iOS 发布包核查与上架准备手册（R05）

> 本手册仅用于内部发版前核查与本地签名参考；**未经负责人明确批准，不执行任何 App Store Connect 提交或生产发布操作**。

## 1. 工程与构建配置核查（已核实源码）

| 检查项 | 当前配置值 | 来源文件 |
| --- | --- | --- |
| 产品名称 / 显示名称 | `Pangyi` / `旁译` | `Pangyi.xcodeproj/project.pbxproj` |
| Bundle Identifier | `com.russianhub.pangyi.ios` | `Pangyi.xcodeproj/project.pbxproj` (`AppConfigRelease`) |
| 版本号 / 构建号 | `0.1.0` / `1` | `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` |
| 最低支持系统 | `iOS 17.0`（iPhone，`TARGETED_DEVICE_FAMILY = 1`） | `ProjectConfigRelease` / `AppConfigRelease` |
| 应用图标 | `AppIcon` | `App/Assets.xcassets` |
| 网络端点 | `https://pangyi-ios-api.knm376870.workers.dev`（强制 HTTPS，无 ATS 豁免） | `App/Info.plist` / `AppConfigRelease` |
| 隐私清单 | `App/PrivacyInfo.xcprivacy`（零追踪、零数据收集、声明 `NSPrivacyAccessedAPICategoryUserDefaults` 原因 `CA92.1`） | `App/PrivacyInfo.xcprivacy` |
| 权限文案 | `NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription`（明确声明仅本机离线识别、录音不上传） | `App/Info.plist` |
| Release 离线兜底隔离 | `OfflineCourseFallbackProtocol` 仅限 `#if DEBUG`；`AppConfigRelease` 已配置 `EXCLUDED_SOURCE_FILE_NAMES = "OfflineData/*.json"` | `App/PangyiApp.swift` / `project.pbxproj` |

## 2. 负责人本地签名、解包检查与 SHA256 生成命令

在 macOS / Xcode 本地执行签名归档后，运行以下命令核实 Release 包体不含调试兜底数据并产出校验和：

```bash
# 1) 检查归档 .app 内不含 OfflineData JSON（预期无输出）
find Pangyi.xcarchive/Products/Applications/Pangyi.app -name "*.json"

# 2) 检查 PrivacyInfo.xcprivacy 已打入主包
test -f Pangyi.xcarchive/Products/Applications/Pangyi.app/PrivacyInfo.xcprivacy && echo "PrivacyInfo OK"

# 3) 生成导出 IPA 的 SHA256
shasum -a 256 Pangyi.ipa > Pangyi.ipa.sha256
```

## 3. App Store 双语描述草案

### 中文（zh-Hans）
- **副标题**：中俄互译、词形重音与系统俄语练习
- **简介**：旁译是一款面向中文学习者的俄语学习与查词应用。支持中俄互译、带重音标注与变格变位提示的核心词典、分级阅读句内点词、A1 词书翻卡与间隔复习，以及零基础字母、语法、重音与情景对话训练。所有收藏、错题、学习进度与查词记录均仅保存在本机，无需注册账号。

### 俄文（ru）
- **Подзаголовок**: Перевод, словарь с ударениями и практика русского
- **Описание**: Pangyi — приложение для изучения русского языка: двусторонний перевод, словарь с ударениями и формами слов, чтение с переводом по нажатию, карточки и интервальное повторение, а также тренажёры алфавита, грамматики и диалогов. Все закладки, ошибки и прогресс хранятся локально на устройстве без регистрации.

## 4. 审核说明、年龄分级与数据删除

- **年龄分级依据**：`4+`（无用户生成公开社交内容、无内购/广告、无第三方追踪 SDK、无账号体系）。
- **审核说明要点**：
  - 无需测试账号；打开即可直接体验全部本机学习与查词/翻译入口。
  - 在线翻译与查词请求在发送前均弹出隐私确认提示，仅发送当前输入文本或单句上下文；麦克风与语音识别仅调用系统 `requiresOnDeviceRecognition` 本机能力，不上传录音。
- **用户数据删除路径**：进入底部「我的（个人中心）」-> 可分类清空查词/问答/同声传译/语音对译/媒体识别记录，或点击底部「清空所有学习记录」一键清除全部本机收藏、历史、进度与学习画像。

## 5. 回退基线与应急回滚

- **历史稳定基线标签**：`before-round-130`（`f2decde`）
- **已合入主干节点**：PR #10（`931ea93`）、PR #11（`6a252ee`）
- **服务端应急止损**：若 Cloudflare Workers 共享免费额度（10,000 Neurons/天）出现异常，直接将 Worker 环境变量 `TRANSLATE_ENABLED` 设为 `false`，`/v1/translate` 将立即返回 `429 translate_disabled` 且 AI 调用量归零（已由 `backend/tests/contract_r04.test.mjs` 验证）。
