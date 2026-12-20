# 遗留事项与所需权限清单

最后更新：2026-12-19（联合开发指令 #001）

## 1. 当前沙箱环境限制导致的待验证项（需 GitHub Actions 运行）

本次在无 Xcode/Swift 工具链、无 Android SDK/Gradle 且无远程 Git 推送凭证的 Linux 沙箱中完成了全部代码编写与后端自动化测试（Node 22 下 59/59 通过），以下构建需在代码推送后由 GitHub Actions 自动执行验证：

1. **iOS 编译与测试（`pangyi-ios`）**：
   - 在 macOS-15 Runner 上执行 `swift test`（验证 `CrossPlatformSyncV2Tests`、`APISignatureTests` 与全部核心单测）及 `xcodebuild` 模拟器编译/UI 测试、无签名 IPA 打包。
2. **Android 编译与测试（`pangyi-android`）**：
   - 在 Ubuntu Runner 上执行 `gradle testDebugUnitTest`（验证 `PangyiRequestSignerTest` 黄金向量与 `CrossPlatformSyncBridgeTest` Sync v2 合并/墓碑测试）及 `gradle assembleDebug` / Flagship APK 打包。

## 2. 所需权限与外部配置清单

| 权限 / 配置项 | 所属平台 | 用途 | 当前状态 |
|---|---|---|---|
| GitHub 仓库写入权限（PAT / SSH Key / GitHub App） | GitHub (`russianhub/pangyi-ios`, `russianhub/pangyi-android`) | 推送本次本地提交分支至远端并触发 CI 流水线 | **缺失（阻塞推送）** |
| Cloudflare D1 开发库创建 + `database_id` 回填 | Cloudflare (`pangyi-ru-dict-dev`) | 执行 `wrangler d1 create pangyi-ru-dict-dev` 并将真实 `database_id` 替换 `backend/wrangler.toml` 中的占位符 `REPLACE_WITH_DEV_D1_DATABASE_ID` | **待负责人配置** |
| GitHub Secrets (`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`) | GitHub Actions (`pangyi-ios`) | 执行 `deploy-worker.yml` 的 dev/production 备份、迁移与部署 | **需确认已在仓库配置** |
| GitHub Environment `production` Required Reviewers | GitHub Settings (`pangyi-ios`) | 强制要求生产部署前由指定负责人人工点击 Approve | **需在仓库 Settings → Environments 配置** |
| Cloudflare Worker Secret `AUTH_JWT_SECRET` | Cloudflare (`pangyi-ios-api-dev`, `pangyi-ios-api`) | 为开发环境与生产环境分别配置高强度随机 JWT 签名密钥（不写入代码仓库） | **需通过 `wrangler secret put` 配置** |
| 生产环境在线翻译开关审批 (`TRANSLATE_ENABLED`) | Cloudflare (`pangyi-ios-api`) | 核验 Workers AI 免费每日神经元额度与生产 D1 绑定后，决定是否将 `wrangler.toml` `[env.production]` 中 `TRANSLATE_ENABLED` 从 `"false"` 切换为 `"true"` | **待负责人审批** |

## 3. 后续可继续迭代的功能优化项（非阻断）

1. **iOS 词书/语法细粒度进度映射到 `CrossPlatformSyncV2`**：目前 iOS 端已同步生词/例句/SRS/阅读笔记/错题/打卡/专注时长/目标/成就/墓碑，后续可将 `WordBooksMemoryState` 各词书内部 `learnedIds`/`masteredIds` 直接双向展开到 `wordbookProgress`。
2. **Android 系统级 TTS 离线俄语语音包检测引导**：当前依赖系统已安装俄语语音引擎，可在设置页增加一键跳转系统 TTS 语音下载引导。
3. **双端端到端联调回归**：待 `pangyi-ios-api-dev` 部署完成后，使用同一账号在 iOS 真机/模拟器与 Android 真机/模拟器上执行一轮完整 8 数据域双向同步验收。
