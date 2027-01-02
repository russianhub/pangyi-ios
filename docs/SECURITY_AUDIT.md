# 旁译双端与后端安全审计报告（指令 #005）

审计日期：2026-12-26（基线：`pangyi-ios` `origin/main` `07c1f7a` / `pangyi-android` `origin/main` `fbeafcb`）
工作分支（本地修复未推送/未部署）：`fix/p0-security-backup-and-translation-privacy`

## 1. 结论摘要

本轮安全整改已完成两项 P0 紧急问题及新发现的 **CRITICAL** 级别 Apple 内购验签漏洞（SEC-01）的本地代码修复与离线单元测试：

| 编号 | 严重度 | 问题 | 当前状态 |
|---|---|---|---|
| P0-5.1 | **P0** | GitHub Actions 公开仓库将明文 D1 SQL 备份上传为 Artifacts（含 11 个未过期历史制品，其中 4 个为生产备份） | **本地已修复，待推送与清理历史制品** |
| P0-5.2 | **P0** | 正式与开发环境默认开启 `TRANSLATE_CACHE_ENABLED = "true"`，D1 `translation_cache` 明文落库译文，缺少隐私过滤、TTL 与行数上限 | **本地已修复，待授权部署与评估历史清理** |
| SEC-01 | **CRITICAL** | `POST /v1/billing/ios/sync` 未对 Apple JWS 进行密码学签名校验，且 `jwsRepresentation` 为可选字段 | **本地已修复（Fail-Closed），待配置已核验根证书指纹并补跑 Node 22 SQLite 测试** |
| SEC-02 | 正向核验 | `POST /v1/billing/redeem` 兑换码扣减使用原子条件更新 | 已通过审查 |
| SEC-03 | 正向核验 | `backend/src/` 全目录无 `console.*` 日志调用，降低正文/凭据泄露面 | 已通过审查 |

## 2. P0-5.1 数据库备份风险与整改

### 2.1 发现证据
- `.github/workflows/deploy-worker.yml`（原 `07c1f7a`）：
  - `deploy-dev` 第 164–171 行直接上传明文 `backend/backups/*.sql`（`d1-backup-dev-*`，保留 14 天）。
  - `deploy-production` 第 201–208 行直接上传明文 `backend/backups/*.sql`（`d1-backup-production-*`，保留 30 天）。
- `backend/scripts/backup_d1.sh`（原 `07c1f7a`）：仅导出明文 SQL，未限制目录/文件权限，也未支持加密导出。
- 历史暴露范围（负责人独立核查反馈）：公开仓库存在 **11 个未过期的 D1 备份制品**，其中 **4 个为生产环境备份**。

### 2.2 本地已完成的修复
- `backend/scripts/backup_d1.sh`：增加 `umask 077`、`chmod 700`（备份目录）及 `chmod 600`（输出文件）；配置 `BACKUP_ENCRYPTION_PASSPHRASE` 时使用 `openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt -pass env:BACKUP_ENCRYPTION_PASSPHRASE` 输出 `.sql.enc` 与 `.sha256` 并删除明文 `.sql`；未配置时仅向 stderr 输出警告，严禁上传。
- `.github/workflows/deploy-worker.yml`：移除所有明文 `backend/backups/*.sql` 上传步骤；改为默认关闭的加密制品上传（仅 `.sql.enc` + `.sql.enc.sha256`，`retention-days: 7`），须同时满足 `vars.ENABLE_ENCRYPTED_BACKUP_ARTIFACT == 'true'` 与实际生成加密文件（`env.*_ENCRYPTED_BACKUP_READY == 'true'`）。

### 2.3 负责人必须执行的后续操作（外部权限阻塞）
1. **先归档、再删除（严禁删除唯一可恢复副本）**：确认至少存在一份离线加密保存、可验证恢复的生产 D1 备份后，逐个删除公开仓库中全部 **11 个未过期历史备份制品**（优先处理 4 个生产备份）。
2. **影响面与凭据评估**：评估历史备份内是否含敏感字段或有效会话，按需轮换 `AUTH_JWT_SECRET` 等 Secret。
3. 后续如需开启加密备份制品上传，在 GitHub Secrets 配置 `BACKUP_ENCRYPTION_PASSPHRASE` 并设置 `vars.ENABLE_ENCRYPTED_BACKUP_ARTIFACT = 'true'`。

## 3. CRITICAL 漏洞修复：Apple 内购 JWS 强制验签（SEC-01）

### 3.1 原缺陷证据
原 `backend/src/billing.mjs` 第 614–632 行（`POST /v1/billing/ios/sync`）中 `if (jws)` 可选，且仅 Base64 解码 `parts[1]` 比对 `productId`/`bundleId`，未校验 ES256 签名与 `x5c` 证书链。

### 3.2 本地已完成的修复
- 新增零依赖纯 Web Crypto 模块 `backend/src/apple_jws.mjs`：
  - 强制要求 `alg === "ES256"` 与 3 段合法 JWS 格式。
  - 完整解析 X.509 `x5c` 证书链（validity 有效期检查、逐级 ECDSA P-256 签名校验），并将根证书 SHA-256 指纹与 `env.APPLE_ROOT_CA_SHA256` 固定值比对。
  - **Fail-Closed**：未配置 `APPLE_ROOT_CA_SHA256` 时返回 `503 apple_root_pin_not_configured`（不臆造或静默放行未固定根证书）。
  - 校验 ES256 签名、比对 `productId`、`bundleId`、`transactionId`，拒绝 `revocationDate` 已撤销交易。
- 更新 `backend/src/billing.mjs`：
  - 默认强制要求 `jwsRepresentation`（缺失返回 `422 missing_jws_representation`）；仅当 `env.ALLOW_UNSIGNED_IOS_SYNC === "true"` 且非生产环境时允许旧版离线测试回退。
  - 验签通过后优先采用 JWS 内的 `environment`、`purchaseDate` 与 `expiresDate`，不再信任客户端伪造的日期与环境字段。
- 部署前须知：生产环境部署前须在 Cloudflare Worker Secrets/Vars 中配置经官方核验的 Apple Root CA – G3 SHA-256 指纹至 `APPLE_ROOT_CA_SHA256`；旧版依赖 Node 22 `node:sqlite` 的 `billing.test.mjs` 如需保持原无 JWS 测试载荷，须在测试环境显式注入 `ALLOW_UNSIGNED_IOS_SYNC: "true"` 或替换为签名测试向量。

## 4. 其他安全审计核验点与验证结果

- **兑换码并发安全（SEC-02）**：`backend/src/billing.mjs` 采用原子条件更新 `WHERE code_hash = ?1 AND revoked = 0 AND used_count < max_uses` 并校验 `consumed?.meta?.changes`。
- **日志脱敏（SEC-03）**：`backend/src/` 全目录检索 `console.*` 结果为 `0` 处。
- **本地验证结果**：
  - `bash -n backend/scripts/backup_d1.sh`：退出码 `0`。
  - `.github/workflows/deploy-worker.yml`：YAML 语法校验通过。
  - `node --test` 非 SQLite 套件（`billing_jws`、`p0_security_privacy`、`security_guard`、`stress-integrity`、`offline-fallback`）：**16/16 通过**（含 OpenSSL 动态生成 EC P-256 X.509 `x5c` 证书链校验、错根拦截、过期拦截、篡改拦截、撤销拦截）。
  - 限制：沙盒环境为 `node v18.20.4`（无 `node:sqlite`），依赖 SQLite 的后端测试需在 Node 22 环境复跑。
