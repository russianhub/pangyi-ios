# 第一阶段与后续任务

## 第一阶段

- [x] 独立 Git 工程、SwiftUI App target、UI 测试 target、Swift Package。
- [x] 中俄界面、四个页面、原品牌图标、系统明暗外观。
- [x] 翻译与词典 HTTPS 客户端，服务未接入时禁用提交，翻译按钮明示联网发送并一键提交，查词另行确认。
- [x] 映射断网、超时、用尽额度、授权失败、服务器错误、异常响应。
- [x] 建立核心测试、UI 测试、100 条译文参考与形态测试清单。
- [x] 配置标准公开 macOS runner 的手动工作流、超时和并发控制。
- [x] 公开仓库可推送，已完成 [macOS 无签名构建与模拟器测试](https://github.com/russianhub/pangyi-ios/actions/runs/48491198538)。
- [x] 句内点词、上下文消歧、词句收藏、会话记录清理和间隔复习已接入。
- [x] 建立本机 HTTPS、SQLite、模拟翻译和配额回归测试，运行方法见 [测试清单](testing.md)。

## 已完成阶段（截至 2026-12-17）

- [x] PR #10（`931ea93`）：完成 `G01–G10` 集成、安全会话默认值、稳定 `FNV-1a` 标识、备份校验、`PrivacyInfo.xcprivacy`、`OfflineData/*.json` Release 剔除与 62 入口能力真实性矩阵（[run 49929920600](https://github.com/russianhub/pangyi-ios/actions/runs/49929920600) 全绿）。
- [x] PR #11（`6a252ee`）：完成 `X04` 翻译工作台输入检查与撤回清空、`X05` 匿名耗时诊断记录器（[run 49943690478](https://github.com/russianhub/pangyi-ios/actions/runs/49943690478) `swift test 167/167`）。
- [x] PR #12（`e44cb16`）：完成 `X01–X03`、`X06–X08`、`R04` 后端合同测试、`R05` 发布核查手册与 `ios.yml` UI 套件拆分（[run 49976113267](https://github.com/russianhub/pangyi-ios/actions/runs/49976113267) `46/46` 后端 + `172/172` 单测 + `smoke 11/11`）。
- [x] PR #13（`f6bec13`）：完成 P2 `X09–X16` 核心模型/单测、内容工厂质量门禁与 `docs/P3_ARCHITECTURE_PLAN.md`（[run 49981947781](https://github.com/russianhub/pangyi-ios/actions/runs/49981947781) `47/47` 后端 + `178/178` 单测 + `smoke 11/11`；主干 [run 49991617995](https://github.com/russianhub/pangyi-ios/actions/runs/49991617995) `entries 10/10`）。
- [x] PR #14（`79dc83c`）：CI 模拟器 SpringBoard 预热与冷启动断言单次重试加固；并实测解包 `Build Unsigned iOS IPA`（[run 49999519084](https://github.com/russianhub/pangyi-ios/actions/runs/49999519084)），确认 Release `.app` 含 `0` 个 `.json` 且含 `PrivacyInfo.xcprivacy`（`G07` 已验证）。

## 上线前优先事项

1. 核对环境。仓库的 Wrangler 配置指向开发 Worker `pangyi-ios-api-dev`，App 默认地址指向 `pangyi-ios-api`。两者不可混作同一次验收。核实数据库隔离、实际配额与停用流程后，才在隔离环境启用模型。
2. 核查词典来源、授权和署名。15 条固定词形测试仅代表回归覆盖，不能代表词库规模或真实准确率。
3. 使用已审核的公开短句评测双向翻译、延迟、失败行为和用量。确认剩余额度后分批评测 100 条语料，人工检查否定、数字与专名。
4. 真机签名后复核发音、字号、VoiceOver、数据清理和请求确认。上线前在目标环境执行端到端验收。
