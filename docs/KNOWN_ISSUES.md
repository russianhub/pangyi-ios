# 旁译双端与后端已知问题与阻塞清单

最后更新：2026-12-26

| 编号 | 类别 | 严重度 | 问题描述与影响 | 责任方 / 下一步 |
|---|---|---|---|---|
| **KI-01** | 数据安全（线上） | **P0** | 公开仓库 GitHub Actions 仍存在 **11 个未过期 D1 备份制品**（含 4 个生产环境备份）。沙盒无 `gh` 与删除权限 | **负责人**：先确认离线加密可恢复备份，再逐个删除制品并评估 `AUTH_JWT_SECRET` 轮换 |
| **KI-02** | 隐私（线上） | **P0** | 生产 Worker 尚未部署 P0 分支，线上 `TRANSLATE_CACHE_ENABLED` 仍处于开启状态；历史 `translation_cache` 行待评估 | **负责人**：审阅并合入/部署 P0 分支，决定是否执行 `DELETE FROM translation_cache;` |
| **KI-03** | 计费安全（配置） | **P0** | 本地 `SEC-01`（`apple_jws.mjs`）已实现 fail-closed 验签，但尚未填入经官方核验的 Apple Root CA – G3 SHA-256 指纹，未配置时生产 `/v1/billing/ios/sync` 将返回 `503` | **负责人 / 部署前**：核验并配置 Worker 变量 `APPLE_ROOT_CA_SHA256` |
| **KI-04** | CI / 构建 | **P1** | 旧版 `backend/tests/billing.test.mjs` 部分用例未携带 `jwsRepresentation`；在 Node 22 CI 复跑前需注入 `ALLOW_UNSIGNED_IOS_SYNC: "true"`（仅非生产）或更新为签名测试向量 | 研发（Node 22 / CI） |
| **KI-05** | iOS 交付 | **P1** | GitHub Actions 未分配到 macOS Runner，最新 IPA 打包受阻；本沙盒无 `swift`/`xcodebuild` | **负责人**：macOS 本地构建或等待 GitHub macOS Runner 恢复 |
| **KI-06** | Stage 45 集成 | **P1** | iOS `TradeWorkbenchView.swift` 与 `OfflineData/trade-workbench.json` 尚未注册进 Xcode `pbxproj` 与 Release `PangyiVault` 封包清单（注：`AppConfigRelease` 默认排除明文 `OfflineData/*.json`）；Android `TradeWorkbenchScreen.kt` 尚未在 `PangyiApp.kt` 挂接导航路由 | 研发（Xcode / Android Studio） |
| **KI-07** | 验证边界 | **P2** | 沙盒仅含 `node v18.20.4`，无法运行依赖 `node:sqlite` 的完整后端测试；`lexicon-v2` 摘要目前仅为观察值，非独立信任锚 | CI（Node 22）/ 后续若需强校验再定固定版本与信任锚方案 |
| **KI-08** | 本地环境遗留 | **P2** | 此前隔离 AGP 运行时在真实 HOME 生成了 `.android/analytics.settings`（普通文件，127 字节），按用户指示暂保持未动 | 待用户明确指令是否清理 |
