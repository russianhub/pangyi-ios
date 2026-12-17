# 测试清单与记录

| 检查 | 结果 / 门槛 |
|---|---|
| Swift 核心 | Linux Swift 6.2.3 实际编译。服务单测覆盖双向请求合同、词条解码、错配地址、空输入、离线/超时/配额/服务异常及复习排程 |
| Apple target 源码 | Swift frontend 用 arm64-apple-ios17.0 目标做语法解析。OpenStep 工程文件与共享 scheme 做结构验证 |
| iOS App 编译和模拟器 | [c4eea4c 的 macos-15 / Xcode 26.2 无签名构建及模拟器测试](https://github.com/russianhub/pangyi-ios/actions/runs/48491198538) 已通过。每次集成须按新提交重新验收 |
| iOS UI | UI 测试覆盖四个标签、服务未配置时按钮禁用及中俄切换。系统明暗、字号和发音需在模拟器或真机复核 |
| 翻译质量 | translation-corpus.tsv 有 100 条方向明确的测试项，源自 50 对自编句子。五个类别每类 20 条，中转俄、俄转中各 50 条。引用译文为评审参考，允许不同正确译法。以盲评标注语义、数字、专名、否定和语体。当前未全量调用 |
| 词形和重音 | morphology-cases.tsv 包含 15 条。在隔离 Linux 环境使用 pymorphy3 2.0.6 对单词调用，15/15 目标原形在前三候选中。该次测试未使用上下文打分，也未验证重音生成。另测 стали、пила、замок、окна 的上下文消歧，以及格、变位、重音，与表中人工预期逐一对照 |
| 离线与失败 | 同时验证断网、重连、取消请求和 HTTP 429/503。界面明确显示失败，不能显示预置译文。验证后端预算耗尽后零增量供应商调用 |
| 隐私和构建产物 | 发布前扫描整个拟提交内容。仓库保存测试数据，无真实用户原文、凭据或证书。应用默认不写入输入与结果，也不在无明确操作时发送 |

## 隔离回归

在仓库根目录使用 Node 24 和 OpenSSL。执行 `node --test backend/tests/worker.test.mjs` 检查 Worker 路由、SQLite 配额与存储失败。执行 `node backend/scripts/eval_morphology.mjs` 检查 15 条固定用例。执行 `node backend/scripts/local_e2e_server.mjs --self-test` 检查本机 HTTPS 消歧。

macOS 上的 `swift test` 还会启动临时 HTTPS 服务，通过真实 Swift 客户端和 SQLite 测试中俄双向翻译及第三次请求的 429 映射。模型返回固定测试文本，不能用于评价译文质量。模拟器 UI 测试使用无后端模式。

运行记录须区分语法检查、Linux 核心编译、Xcode 模拟器编译、UI 测试和真机。完成后记录提交 SHA、runner、Xcode 版本和结果链接。

## 最新集成验证记录（`gemini/integration-174`）

- **2026-12-16（提交 `4ac3433` / `30cb9ac`）**：
  - Node.js `v22.14.0` 后端测试：`36/36` 通过；`backend/scripts/eval_morphology.mjs`：`15/15` 通过（`LEMMA_TOP1=15/15`、`STRESS_TOP1=15/15`、`ANALYSIS_TOP1=15/15`）。
  - `macos-15` / Xcode 26.2（run `49789274557`、`49802858781`）：无签名模拟器构建通过；`swift test` **164/164** 全量通过；`PangyiUITests` **20/21** 通过，仅 `testRounds130To174HubEntriesOpenInOrder` 因 `GrammarHomeView` 在 UI 测试模式下读取残留 `lastVisitedLesson` 自动跳转失败。
- **2026-12-16（提交 `7ad07bf`）**：已修复 `GrammarHomeView` UI 测试自动跳转问题并将 `OfflineCourseFallbackProtocol` 限定于 `#if DEBUG`；因 GitHub 公共 `macos-15` runner 队列满载超 15 分钟，`49812365970` 与 `49816351238` 被平台自动取消，已重派 run `49821110550`。
- **2026-12-16（提交 `a7af390`，[run 49929920600](https://github.com/russianhub/pangyi-ios/actions/runs/49929920600)）— 全量 CI 绿灯通过**：
  - `macos-15` / Xcode 26.2 无签名模拟器构建：通过（含 `App/PrivacyInfo.xcprivacy` 打包）。
  - 后端测试：`36/36` 通过（`fail 0`）；`backend/scripts/eval_morphology.mjs`：`15/15` 通过（`LEMMA_TOP1=15/15`、`STRESS_TOP1=15/15`、`ANALYSIS_TOP1=15/15`）。
  - `swift test`：**164/164** 通过（`0 failures`）。
  - `PangyiUITests`：**21/21** 通过（`0 failures`，`1969s`），模拟器截图已导出并上传至 `Pangyi-screenshots` 产物。

## 2026-12-17 主干验收与 Release IPA 解包记录

- **PR #12（`c3c029b` → merge `e44cb16`，[run 49976113267](https://github.com/russianhub/pangyi-ios/actions/runs/49976113267)，`ui_suite=smoke`）**：无签名构建通过；后端/合同/体验审计 `46/46`；形态学 `15/15`；`swift test` **172/172**；`PangyiUITests` `smoke` **11/11**（`403.0s`，`0` 失败）。
- **PR #13（`9e87ac1` → merge `f6bec13`，[run 49981947781](https://github.com/russianhub/pangyi-ios/actions/runs/49981947781)，`ui_suite=smoke`）**：无签名构建通过；后端/合同/体验/内容工厂 `47/47`；形态学 `15/15`；`swift test` **178/178**；`PangyiUITests` `smoke` **11/11**（`340.4s`，`0` 失败）。
- **主干全入口回归（`f6bec13`，[run 49991617995](https://github.com/russianhub/pangyi-ios/actions/runs/49991617995)，`ui_suite=entries`）**：无签名构建通过；后端 `47/47`；形态学 `15/15`；`swift test` **178/178**；`PangyiUITests` `entries` **10/10**（`1743.7s`，`0` 失败）。合计 `smoke 11/11 + entries 10/10 =` **21/21 全绿**。
- **Release 无签名 IPA 解包核验（`79dc83c`，[run 49999519084](https://github.com/russianhub/pangyi-ios/actions/runs/49999519084)）**：
  - `Pangyi.ipa` 体积：`4,710,420` 字节（约 4.49 MB）
  - `SHA256`：`d9a82911057ff75a36a7ce510b24392f41c02c579d0dd287c16b8b9a4f8b9546`
  - `Payload/Pangyi.app` 内 `.json` 文件数：**`0` 个**（11 份 `OfflineData/*.json` 已确认剔除）
  - `Payload/Pangyi.app/PrivacyInfo.xcprivacy`：**已打包**
