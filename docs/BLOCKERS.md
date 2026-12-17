# 当前阻塞与待决策清单（2026-12-17）

> 注：PR #10（`931ea93`）、PR #11（`6a252ee`）、PR #12（`e44cb16`）、PR #13（`f6bec13`）、PR #14（`79dc83c`）均已合入 `main`。主干已验证：后端与质量门禁 `47/47`、形态学 `15/15`、`swift test 178/178`、`PangyiUITests` `smoke 11/11 + entries 10/10 = 21/21` 全绿；Release 无签名 `Pangyi.ipa`（[run 49999519084](https://github.com/russianhub/pangyi-ios/actions/runs/49999519084)，SHA256 `d9a82911057ff75a36a7ce510b24392f41c02c579d0dd287c16b8b9a4f8b9546`）已解包确认 `0` 个 `.json` 且包含 `PrivacyInfo.xcprivacy`。

1. **真机与在线生产环境验证（G04 / G05 / G09 / X05 / R01 / R03）**
   - 当前无实体签名 iPhone 与 Cloudflare 生产凭证：Wi-Fi/蜂窝网冷热请求分段耗时、线上真实 Neurons 余量、真机相机/麦克风/离线语音权限、深浅色/最大字号/VoiceOver 以及旧版覆盖升级不丢数据需在真机签名环境完成。

2. **本地正式签名与发版审批（R05 / R06）**
   - 按 `docs/RELEASE_CHECKLIST.md` 在本地 macOS 完成签名归档与 TestFlight/App Store 审核前复核；未经负责人明确批准不提交商店。

3. **后续可选 UI 细项与 P3 演进（非 P0 阻塞）**
   - 首页内实时搜索输入、首次启动 5 道摸底题、词书再扩 2 本 40 词、CSV/TSV 导入页、语法先修关系图与原生 WidgetKit Extension 均已记录于后续迭代，P3 架构边界见 `docs/P3_ARCHITECTURE_PLAN.md`。
