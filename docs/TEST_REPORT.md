# 旁译双端与后端测试验证报告

最后更新：2026-12-26（基线：`pangyi-ios` `07c1f7a` + `fix/p0-security-backup-and-translation-privacy`；`pangyi-android` `fbeafcb` + `feat/stage45-trade-workbench`）

## 1. 本轮已执行的自动化验证（实测通过）

运行环境：`node v18.20.4`、`python3`、`openssl`、`bash`（云端沙盒，无 `node:sqlite` / `swift` / `gradle`）。

| 测试文件 / 检查项 | 结果 | 覆盖重点 |
|---|---|---|
| `backend/tests/trade-workbench.test.mjs` | **5/5 通过** | 84 术语 / 24 模板 / 14 风险规则下限、ID 唯一性、`U+0301` 重音位置、零外链/零 PII、跨端正则 `[а-яё]*`、商务文本触发 `BYPASS-PRIVATE` |
| `backend/tests/billing_jws.test.mjs` | **4/4 通过** | 缺失/畸形/非 ES256 拦截、未配 `APPLE_ROOT_CA_SHA256` fail-closed（503）、真实 ES256 验签与篡改/错商品/错 Bundle/错交易/撤销拦截、OpenSSL EC P-256 X.509 `x5c` 证书链校验（合法/错根/过期） |
| `backend/tests/p0_security_privacy.test.mjs` | **5/5 通过** | `isSafeForPublicTranslationCache` 过滤、`/v1/translate` 私密旁路 `BYPASS-PRIVATE`（0 D1 写 / 0 内存写）、`wrangler.toml` 双环境默认关闭、`deploy-worker.yml` 无明文 SQL 上传、`backup_d1.sh` 权限与加密加固 |
| `backend/tests/security_guard.test.mjs` | **4/4 通过** | `PY-HMAC-V1` 签名向量、防重放/篡改、IP 限流与安全响应头、Attestation Challenge |
| `backend/tests/stress-integrity.test.mjs` | **2/2 通过** | 全 `backend/data/*.json`（含新增 `trade-workbench.json`）每个 `U+0301` 重音严格落在西里尔元音上 |
| `backend/tests/offline-fallback.test.mjs` | **1/1 通过** | 离线 JSON 包与 `pbxproj` 资源核验 |
| **合计（非 SQLite 套件）** | **21/21 通过** | 退出码 `0` |
| `bash -n backend/scripts/backup_d1.sh` | 通过 | 退出码 `0` |
| `.github/workflows/deploy-worker.yml` YAML 校验 | 通过 | 语法合法 |
| `trade-workbench.json` 三端 SHA-256 同源校验 | 通过 | `9149f2c61d50309101c1011e8c5ebeaf0e4d4242d4fc6713aaf92c951e6800cf`（后端 / iOS / Android 一致） |

## 2. 历史已验证证据（早于本次 Stage 45 / P0 分支）

以下结果源自此前轮次已完成的独立验证，**不得等同于当前新分支的最终集成测试**：
- Android 词库下载脚本（`scripts/download_lexicon_packs.sh`）：10/10 离线 mock 测试通过；默认公开源 `lexicon-v2` 真实 HTTPS 下载及只读 `PRAGMA quick_check = ok`；隔离 Debug 集成 `testDebugUnitTest`（29/29 通过）与 `assembleDebug`（占位 API，APK 词库 SHA-256 与下载文件一致）。
  - 观察到的摘要（非独立信任锚）：
    - `pangyi-ru-210k-v2.sqlite`: `a7266bafc68a65c63027084a94412ce2fedb4e3d762d15c996a87825266d27bb`
    - `pangyi-zh-ru-v2.sqlite`: `6e947ba260f5624fb1c3f209e31d8b9eecb92d35e44b49ba46fe75ad9b84aaea`

## 3. 未验证范围（必须如实补测）

- **Node 22 `node:sqlite` 后端测试套件**：`billing.test.mjs`、`leaderboard_privacy.test.mjs`、`worker.test.mjs`、`unified_cross_platform.test.mjs`、`cloud_account.test.mjs` 等依赖 Node 22 原生 `node:sqlite`，本沙盒为 `node v18.20.4`，需在 CI/Node 22 复跑。
- **iOS 编译与打包**：`TradeWorkbenchView.swift` 尚未经 `xcodebuild` / Simulator 编译与 UI 测试；GitHub Actions 近期未分配到 macOS Runner，最新 IPA 打包待恢复。
- **Android Stage 45 编译与挂接**：`TradeWorkbenchScreen.kt` 尚未加入 `PangyiApp.kt` 路由，也未运行 Gradle 编译与 `testDebugUnitTest`。
- **真实环境联调**：排行榜隐私真机验证、StoreKit 2 沙盒/生产 JWS 端到端验签（需先配置 `APPLE_ROOT_CA_SHA256`）、生产 Worker 部署后健康检查。
