# 待办与阻塞任务队列（PENDING_TASKS）

最后更新：2026-12-27

## A. 需负责人集中介入的外部权限阻塞（仅 5 项）
1. **删除公开仓库剩余 4 个未过期生产 D1 备份制品**（操作前先确认已有离线加密可恢复副本；同时评估是否轮换 `AUTH_JWT_SECRET`）。
2. **推送并合入当前本地安全分支、部署生产 Worker**（使 `TRANSLATE_CACHE_ENABLED="false"` 与禁传明文 SQL 在线上真正生效），并决定是否清空历史 D1 `translation_cache`。
3. **配置 `APPLE_ROOT_CA_SHA256`**（Apple Root CA – G3 官方指纹）至 Cloudflare Worker，避免生产 `/v1/billing/ios/sync` fail-closed 返回 `503`。
4. **恢复 macOS/Xcode 构建或 CI macOS Runner**，完成 iOS 最新 IPA 打包、Stage 45 `pbxproj`/`PangyiVault` 挂接及 Node 22 `node:sqlite` 全量回归。
5. **此前遗留项**：真实 HOME 下 `.android/analytics.settings`（127 字节普通文件）保持未动，如需清理请明确指示。

## B. 沙盒内可继续自主推进的工程队列
1. **Stage 46 46-B/C**：编写 iOS/Android 水平诊断与学习路径 UI 组件。
2. **Stage 49 & 50**：基于 `morphology-cases.tsv`（300 条）构建六格专项训练与动词体/运动动词训练离线数据包与评测引擎。
3. **Stage 53**：基于同形异音词库构建重音与易混词专项训练模块（复用 `lexicon-extensions.json` 与 `morphology-cases.tsv`）。
4. **Stage 57 & 58**：纯离线俄语人名/父称转换引擎与俄罗斯地址/日期/数字/金额转换引擎（零云成本、高单元测试覆盖率）。
5. **Stage 45-D**：在可编译环境完成 `PangyiApp.kt` 与 `PangyiVault` 挂接并回归。
