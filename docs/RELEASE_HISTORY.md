# 旁译双端发布与关键合入记录

最后核验：2026-12-26（仅记录 `git log origin/main` 可核验提交，不臆造未发生发布）

## 1. iOS 与统一后端（`russianhub/pangyi-ios`）

| 提交 | 说明 |
|---|---|
| `07c1f7a` | **PR #51**：管理后台直接发放 Pro / 批量运维 API、iOS 7 天试用 CTA 与管理订阅链接、Android OTA 静态 Feed |
| `9bd9540` | **PR #50**：零 Neuron 翻译缓存、智能兑换码粘贴、Paywall 信任条与官网展示页（注：缓存已于本地 P0 分支默认关闭） |
| `99d943d` | **PR #49**：API 与 iOS 排行榜金色 PRO Express 徽章、官网 SEO/OG 素材 |
| `9aa8e12` | **PR #48**：Pro 翻译配额漏斗、Anki/CSV 导出、计费运维 CLI 与官网升级 |
| `fcb4816` | **PR #47**：商业化 v1（StoreKit 2 Paywall、兑换码、分层配额与法律页面） |
| `e3c3c5b` | **PR #46**：6 卡快捷查词坞（AI 助记、词形弹窗与自定义引擎管理） |
| `347eef0` | **PR #45**：通用离线词形、SQLite 形态回填与中文优先排序 |
| `a663c1f` | **PR #44**：#003 统一排行榜默认隐藏与双端隐私全面排查 |
| `5807df2` | **PR #43**：统一 Cloudflare 后端与 Sync v2 跨端同步 |
| `0fc9b18` | **PR #42**：App Store 5.1.1(v) 应用内永久注销账号、隐私清单与出口合规 |

**本地未推送修复分支**（`fix/p0-security-backup-and-translation-privacy`，基于 `07c1f7a`）：
- 移除 CI 明文 D1 SQL 制品上传并加固 `backup_d1.sh`（P0-5.1）。
- 默认关闭 `TRANSLATE_CACHE_ENABLED`，增加敏感内容旁路、TTL 与行数上限（P0-5.2）。
- 新增 `apple_jws.mjs` 强制 ES256 / `x5c` 验签并 fail-closed（SEC-01）。

## 2. Android（`russianhub/pangyi-android`）

| 提交 | 版本 / PR | 说明 |
|---|---|---|
| `fbeafcb` | **`v3.9.2`（PR #7）** | 静态 Feed 应用内 OTA 更新检查器 |
| `9d0f4ef` | **`v3.9.1`（PR #6）** | 智能兑换码粘贴、信任条与 ¥0.19/天价格锚点 |
| `0ccdb9f` | **PR #5** | 排行榜金色 PRO Express 徽章 |
| `3797b60` | **`v3.9.0`（PR #4）** | Pro 翻译配额漏斗、CSV/Anki 导出 |
| `f38a3b7` | **PR #3** | Android Pro 权益/兑换码 Paywall 与 iOS PR #45/#46 词形及 6 卡快捷坞对齐 |
| `4a9cc73` | **PR #2** | 统一排行榜隐私设置、账号注销与 fail-closed 默认值 |
| `2427756` | **PR #1** | 统一 Cloudflare 后端、Sync v2 与 `PY-HMAC-V1` 签名 |
