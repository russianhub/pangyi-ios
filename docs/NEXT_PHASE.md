# 旁译下一阶段执行路线图（#008—#012）

最后更新：2026-12-26（预算硬约束：新增云服务支出 **0 元/月**）

## P0（立即由负责人配合闭环）
1. **清理历史公开 D1 备份制品（11 个，先归档后删）**并评估密钥/会话轮换风险。
2. **合入并部署 P0 安全分支**（停止线上明文翻译缓存与明文 SQL 制品上传），决定是否清空历史 `translation_cache`。
3. **配置 `APPLE_ROOT_CA_SHA256`**（Apple Root CA – G3 官方指纹）并在 Node 22 环境复跑全部后端测试（包含 `billing.test.mjs`）。

## P1（双端编译挂接与交付恢复）
1. **Stage 45 正式挂接（45-D）**：
   - iOS：将 `TradeWorkbenchView.swift` 与 `trade-workbench.json` 加入 `pbxproj`（及 Release `PangyiVault` 封包清单），挂载学习中心/工具页入口并跑模拟器回归。
   - Android：在 `PangyiApp.kt` 挂载 `TradeWorkbenchScreen` 路由，连接 `ttsManager`、查词弹窗与隐私翻译页，跑 `testDebugUnitTest` 与 `assembleDebug`。
2. **恢复 iOS 最新 IPA 打包**并补齐排行榜隐私真机联调（#003 闭环）。

## P2（#008—#012 产品体验、评测与商业化）
1. **#008 首页视觉与交互升级**：精简首屏卡片层级、突出每日学习主路径与 Stage 45 外贸快捷入口。
2. **#009 俄语语言深度与评测集扩容**：将 `morphology-cases.tsv` 扩至 300+ 用例、`translation-corpus.tsv` 扩至 500+ 语料，维持 `U+0301` 重音 100% 校验通过。
3. **#010 学习闭环与跨端同步复核**：真机核验生词/错题/复习/阅读笔记/外贸收藏词条 Sync v2 幂等合并与注销全表清理。
4. **#011 商业化与免费额度护栏复核**：核验 10 免费 / 100 Pro / 300 全局熔断与兑换码原子扣减，保持零新增云成本。
5. **#012 上线前终审**：补齐商店截图、隐私政策文案同步（明确翻译默认不落缓存）与 `RELEASE_CHECKLIST.md` 签收。
