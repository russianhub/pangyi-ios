# 旁译双端联合研发阶段进度表

最后更新：2026-12-26（对应总指令 `#005—#012`）

| 阶段 / 指令 | 任务范围 | 当前状态 | 关键证据与阻塞说明 |
|---|---|---|---|
| **#001** | `PY-HMAC-V1` 签名、统一后端、Sync v2、CI/CD 审批流 | ✅ 已完成 | `pangyi-ios` PR #43、`pangyi-android` PR #1 |
| **#003** | 排行榜隐私整改（默认隐藏 + 注销全表级联删除） | ✅ 后端已修 / 真机待验 | `pangyi-ios` `a663c1f`（PR #44）、`pangyi-android` `4a9cc73`（PR #2） |
| **PR #45–#51** | 离线词形与 6 卡快捷坞、商业化 Pro/兑换码/试用/OTA Feed | ✅ 已合入主干 | `pangyi-ios` `07c1f7a`、`pangyi-android` `fbeafcb`（`v3.9.2`） |
| **#005.1 (P0)** | 停止明文 D1 SQL 备份上传，改用加密备份与受控保留期 | 🟡 本地已修 / 待线上清理 | 分支 `fix/p0-security-backup-and-translation-privacy`；11 个历史公开制品（4 个生产）需负责人先归档后删 |
| **#005.2 (P0)** | 关闭默认翻译持久化缓存，增加 PII 过滤、TTL 与行数上限 | 🟡 本地已修 / 待授权部署 | `wrangler.toml` 双环境默认 `"false"`；历史 D1 `translation_cache` 清空待负责人决策 |
| **#005.3 (P0/SEC-01)** | 全面安全审计 + 修复 Apple StoreKit 2 JWS 强制验签漏洞 | 🟡 本地已修 / 待配根指纹 | 新增 `backend/src/apple_jws.mjs` + `billing_jws.test.mjs`；需配置已核验的 `APPLE_ROOT_CA_SHA256`；Node 18 非 SQLite **16/16 通过** |
| **#006** | 双端交付对齐、文档补齐、iOS IPA 打包恢复 | 🟡 进行中 | 已补齐 `FEATURE_MATRIX`、`STAGE_PROGRESS`、`RELEASE_HISTORY`、`COST_CONTROL`、`SECURITY_AUDIT`、`PRIVACY_AUDIT`；GitHub macOS Runner 分配与 `gh` 权限受阻 |
| **#007** | Stage 45 外贸商务工作台 | 🟡 45-A/B/C 文件已就绪 / 待双端编译与挂接 | 已完成离线包三端同源校验（47 KB）、iOS `TradeWorkbenchView.swift`、Android `TradeWorkbenchScreen.kt`；待 Xcode/Gradle 编译与导航/资源挂接 |
| **#008–#012** | 首页视觉升级、俄语评测集扩容（300+/500+）、学习闭环、商业化额度与发布清单 | 🟡 #009 数据达标（300 / 500） | `morphology-cases.tsv` **300 行**、`translation-corpus.tsv` **500 行**全量重音/格式校验通过；余 #008/#010–#012 |
