# 旁译 iOS · Pangyi iOS

面向 iOS 17+ 的 SwiftUI 中俄翻译、词典和学习客户端。首发范围为免费联网使用。

## 当前状态

四个原生页面支持中文、俄文和系统浅色、深色外观。翻译与查词只会在配置 HTTPS 服务、用户确认发送后请求 API。仓库默认无服务地址。已提供只监听本机的 [联网开发服务](dev/README.md)，由 MyMemory 和俄语维基词典返回公开测试样例的真实数据。未配置时界面会如实显示未接入。系统俄语朗读在真实译文或词条可用时调用。复习和账号展示接入状态，收藏、历史、复习数据持久化及同步进入后续任务。

## 开发

- 用 Xcode 打开 `Pangyi.xcodeproj`，选择 `Pangyi` scheme 和 iPhone 模拟器。iOS 应用及 UI 测试需要 macOS/Xcode。
- Windows 或 Linux 可编辑工程、审核资源、测试服务合同。装有 Swift 工具链时运行 `swift test`，编译并执行纯 Swift 核心测试。测试内的 HTTP 固定响应只用于单元测试。
- GitHub Actions 的 **Pangyi iOS Build and Tests** 手动触发，仅在公开仓库使用标准 `macos-15` runner。工作流做无签名模拟器构建、核心测试和 UI 测试。iPhone 真机另需有效签名。
- 如需连隔离开发服务，可在 Xcode 通过本地配置指定 `PANGYI_API_BASE_URL`，或在命令行传入该 build setting。只放 HTTPS 基础 URL，不能放 API 密钥。不要把本地配置、生产凭据和签名材料提交到仓库。地址开放之前需确认套餐、限额及用户文本处理条款。

## 工程结构

| 路径 | 职责 |
|---|---|
| `App/PangyiApp.swift` | 四栏导航、双语选择、账号和复习接入状态 |
| `App/ServiceScreens.swift` | 翻译与查词界面、取消请求、系统语音、用户确认后发送 |
| `Sources/PangyiCore/API.swift` | HTTPS POST、超时、无缓存与 Cookie 的会话、重定向拒绝、错误映射 |
| `Sources/PangyiCore/Translation.swift` | 双向翻译服务合同，输入长度与非空返回校验 |
| `Sources/PangyiCore/Dictionary.swift` | 词典服务合同，原形、重音、词形与例句模型 |
| `Sources/PangyiCore/Learning.swift` | 复习排程核心 |
| `Tests/`、`UITests/` | 核心服务单测及应用导航/语言切换 UI 测试 |
| `docs/` | 开发与验收清单、翻译语料、词形测试用例 |

翻译合同 `POST /v1/translate` 接收 `text`、`source`、`target`，返回 `translation`。语言键为 `zh-Hans` 和 `ru`。查词合同 `POST /v1/lookup` 接收 `query`，返回 `entries`。每条含 `id`、`lemma`、`gloss` 与可选 `stress`、`forms`、`examples`。两接口的真实服务接入、语言质量和部署权限待验证。账户域与平台 API 隔离，后续通过独立认证与同步接入。收藏和历史的持久化也单独接入，当前复习排程仅存在于核心模块及测试。

图标来自用户现有品牌资产 [旁译 Windows 图标](https://github.com/russianhub/pangyi/blob/a5ff3c2844f1351b4479e2405e3cf331fd6cb045/assets/brand/icon-1024.png)，iOS PNG 使用品牌米色填充透明外缘，保留原图案。项目开源许可证由项目所有者决定。
