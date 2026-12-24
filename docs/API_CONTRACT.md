# 旁译统一后端 API 契约（iOS / Android 共享）

最后更新：2026-12-20

## 1. 服务基础地址

- **生产环境（Production）**：`https://pangyi-ios-api.knm376870.workers.dev`
- **开发环境（Dev）**：`https://pangyi-ios-api-dev.<subdomain>.workers.dev`（与独立 D1 数据库 `pangyi-ru-dict-dev` 绑定）
- 影响边界：本 Worker 独立部署，不影响「旁译听见」「俄语星球」及「旁译 Windows」。

## 2. PY-HMAC-V1 请求签名协议（双端强制）

所有 `POST /v1/*` 请求在启用 `REQUIRE_CLIENT_SIGNATURE="true"` 时必须携带以下请求头：

| Header | 说明 |
|---|---|
| `X-Pangyi-Client` | 客户端标识（如 `pangyi-ios` / `pangyi-android`） |
| `X-Pangyi-Key-Id` | 固定为 `v1` |
| `X-Pangyi-Timestamp` | Unix 秒级时间戳（允许 ±300 秒时钟偏移） |
| `X-Pangyi-Nonce` | 16~64 位随机十六进制字符串（服务端防重放缓存） |
| `X-Pangyi-Signature` | 64 位小写 Hex 的 HMAC-SHA256 签名 |

### 密钥派生与签名原文
1. 将 4 段 8 字节分片（A/B/C/D）按序拼接为 32 字节 IKM。
2. 使用 HKDF-SHA256：`salt = "py.api.hmac.v1.salt"`，`info = "com.pangyi.ios.api.hmac.v1"`，派生 32 字节密钥 `K`。
3. 计算请求体 UTF-8 字节的 SHA-256 小写 Hex `bodySha256`。
4. 构造规范串：
   ```text
   PY-HMAC-V1\n{METHOD}\n{PATHNAME}\n{TIMESTAMP}\n{NONCE}\n{BODY_SHA256}
   ```
5. 计算 `HMAC-SHA256(K, canonical)` 输出小写 Hex。

### 跨端黄金测试向量（Worker / iOS / Android 一致校验）
- `method`: `POST`
- `pathname`: `/v1/arena/register`
- `timestamp`: `1766201600`
- `nonce`: `0123456789abcdef0123456789abcdef`
- `rawBody`: `{"username":"pangyi_vip"}`
- 预期 `X-Pangyi-Signature`: `765ed66932163d494381fa428b85f688d4b8ae885bdf983d36a37e7b15725153`

## 3. 核心接口清单

### 3.1 健康检查
- `GET /v1/health`（免签名）
  - 返回 `200`: `{ ok, service, translateEnabled, signatureRequired, timestamp }`

### 3.2 统一账号与自习室（Arena + Cloud 互通）
服务端认证同时兼容 **Arena HS256 JWT** 与 **不透明 `sessions` Token**（`Authorization: Bearer <token>`），密码校验兼容 PBKDF2 100k 与历史 60k 迭代。

| 接口 | 方法 | 鉴权 | 核心请求参数 | 核心响应 |
|---|---|---|---|---|
| `/v1/arena/register` | POST | 无 | `username`, `password`, `email?`, `displayName?`, `avatarId?`, `studyGoal?`, `mottoRu?`, `guestFocusSeconds?`, `platform` (`"ios"`/`"android"`) | `201 { token, user, stats }` |
| `/v1/arena/login` | POST | 无 | `identifier`（兼容 `account`/`username`）, `password`, `platform?` | `200 { token, user, stats }` |
| `/v1/arena/logout` | POST | Bearer | `{}` | `200 { ok: true }` |
| `/v1/arena/me` | POST | Bearer | `{}` | `200 { user, stats }` |
| `/v1/arena/profile` | POST | Bearer | `displayName?`, `avatarId?`, `studyGoal?`, `mottoRu?`, `isAnonymousOnBoard?` | `200 { user, stats }` |
| `/v1/arena/heartbeat` | POST | Bearer | `deltaSeconds`, `activity`, `clientDate?` | `200 { ok, acceptedSeconds, stats }` |
| `/v1/arena/leaderboard` | POST | 可选 Bearer | `scope` (`today`/`week`/`total`/`league`), `goal?`, `limit?` | `200 { entries, myEntry, totalLearners, ... }` |
| `/v1/arena/cheer` | POST | Bearer | `toUserId`（兼容 `targetUserId`）, `kind` (`tea`/`kvass`/`molodets`) | `200 { ok, cheersReceived }` |
| `/v1/auth/register` | POST | 无 | `username`, `password`, `displayName?`, `platform` | `201 { token, user }` |
| `/v1/auth/login` | POST | 无 | `username`（兼容 `identifier`）, `password`, `platform?` | `200 { token, user }` |
| `/v1/leaderboard/submit` | POST | Bearer | `score`, `savedWords`, `checkInDays`, `streakDays`, `displayName?`, `platform` | `200 { ok, rank, score, ... }` |
| `/v1/leaderboard/top` | POST | 可选 Bearer | `limit?` | `200 { entries, myRank }` |

### 3.3 云端同步（Sync v2，向后兼容 v1）
| 接口 | 方法 | 鉴权 | 核心请求参数 | 核心响应 |
|---|---|---|---|---|
| `/v1/sync/pull` | POST | Bearer | `{}` | `200 { found, payloadJson, schemaVersion, platform, updatedAt, revision, deviceId, clientUpdatedAt }` |
| `/v1/sync/push` | POST | Bearer | `payloadJson`, `schemaVersion` (`2`), `platform`, `baseRevision?`, `idempotencyKey?`, `deviceId?`, `clientUpdatedAt?` | `200 { ok, updatedAt, schemaVersion, revision, deduplicated, deviceId }` 或 `409 { error: "sync_conflict", serverRevision, serverUpdatedAt, serverPayloadJson, ... }` |

### 3.4 在线翻译与词典
| 接口 | 方法 | 说明 |
|---|---|---|
| `/v1/translate` | POST | 参数 `{ text, source: "ru"\|"zh-Hans", target: "zh-Hans"\|"ru" }`；支持 `TRANSLATE_TIMEOUT_MS`（默认 15000ms）超时熔断 |
| `/v1/lookup` | POST | 词形还原与 Wiktionary 词条查询 |

### 3.5 统一排行榜隐私与账号注销（P0 隐私规范）
所有榜单与隐私接口均返回 `Cache-Control: no-store, no-cache, must-revalidate, private` 与 `Pragma: no-cache`，禁止边缘或代理缓存。

| 接口 | 方法 | 鉴权 | 核心请求参数 | 核心响应 |
|---|---|---|---|---|
| `/v1/privacy/leaderboard` | GET | Bearer | 无 | `200 { ok: true, leaderboardPublic: boolean, isAnonymousOnBoard: boolean, updatedAt: string\|null }`（异常时 fail-closed 返回 `false`） |
| `/v1/privacy/leaderboard` | PATCH / POST | Bearer | `{ leaderboardPublic: boolean }` | `200 { ok: true, leaderboardPublic, isAnonymousOnBoard, updatedAt }` |
| `/v1/arena/leaderboard` | GET / POST | 可选 Bearer | `scope` (`today`/`week`/`month`/`total`/`league`), `goal?`, `limit?`, `offset?` | `200 { entries, myEntry, viewerStats, totalLearners, limit, offset, ... }`（SQL 阶段排除隐藏用户；隐藏用户 `myEntry: null`，个人统计通过 `viewerStats` 私有返回） |
| `/v1/leaderboard/top` | POST | 可选 Bearer | `limit?`, `offset?` | `200 { entries, myRank, myStats, totalLearners, limit, offset }`（SQL `INNER JOIN users` 仅返回 `leaderboard_public = 1` 用户；隐藏用户 `myRank: null`） |
| `/v1/leaderboard/submit` | POST | Bearer | `score`, `savedWords`, `checkInDays`, `streakDays`, `displayName?`, `platform` | `200 { ok: true, leaderboardPublic, rank: number\|null, score, ... }`（始终保存个人成绩；隐藏用户 `rank: null`） |
| `/v1/arena/cheer` | POST | Bearer | `toUserId`, `cheerType` (`tea`/`kvass`/`molodets`) | `200 { ok, cheersReceived }`；目标用户隐藏时返回 `404 { error: "target_not_found" }` |
| `/v1/arena/account` | DELETE | Bearer | 无 | `200 { ok: true, deleted: true }`（级联删除用户、会话、点赞、学习时长、积分榜与同步快照，JWT 立即失效） |
| `/v1/auth/delete` | POST | Bearer | `{}` | 同 `DELETE /v1/arena/account` |

> **防旧客户端绕过规则**：`PATCH /v1/arena/profile` 仅接受显式 `leaderboardPublic: true` 开启公开；旧版客户端仅发送 `isAnonymousOnBoard: false` 时不会自动开启公开（但 `isAnonymousOnBoard: true` 仍可随时关闭公开）。

### 3.6 商业化权益、StoreKit 2 同步与兑换码（Commercialization v1）
所有账单与权益接口均要求 `PY-HMAC-V1` 请求签名，其中用户态接口需同时携带 Bearer Token（兼容 `/v1/auth/*` 与 `/v1/arena/*` 令牌），并支持 iOS ⇄ Android 跨端权益自动共享。

| 接口 | 方法 | 鉴权 | 核心请求参数 | 核心响应 |
|---|---|---|---|---|
| `/v1/billing/catalog` | GET / POST | 签名 | 无 / `{}` | `200 { version, iosBundleId, quotas, iosProducts, redeemPlans, legalLinks, proBenefits }` |
| `/v1/billing/entitlement` | GET / POST | Bearer | 无 / `{}` | `200 { userId, tier, isPro, planId, source, status, isLifetime, expiresAt, quota: { dayUtc, translateUsed, translateLimit, translateRemaining, customEngineLimit } }` |
| `/v1/billing/ios/sync` | POST | Bearer | `{ productId, transactionId, originalTransactionId, bundleId, environment?, purchasedAt?, expiresAt?, jwsRepresentation? }` | `200 { ok: true, synced: true, entitlement }`；交易已绑定他人账号返回 `409 transaction_owned_by_another_account` |
| `/v1/billing/redeem` | POST | Bearer | `{ code, platform? }` | `200 { ok: true, redeemedPlanId, durationDays, isLifetime, entitlement }`（支持在已有 Pro 有效期上自动顺延） |
| `/v1/billing/admin/codes/generate` | POST | `x-billing-admin-secret` | `{ planId, count?, maxUses?, batchName?, expiresAt? }` | `200 { ok: true, batchName, planId, codes: ["PY-..."] }` |
| `/v1/billing/admin/codes/revoke` | POST | `x-billing-admin-secret` | `{ code? \| batchName? }` | `200 { ok: true, revokedCount, target, batchName? }` |
| `/v1/billing/admin/stats` | GET / POST | `x-billing-admin-secret` | 无 | `200 { ok: true, users: { total, activePro, lifetimePro, conversionRatePct, proBySource }, redeemCodes: { totalCodes, revokedCodes, totalRedeemed, batches }, todayTranslate }` |

## 4. 统一规范错误码

| HTTP 状态 | `error` 错误码 | 含义与客户端处理建议 |
|---|---|---|
| 400 | `invalid_json`, `invalid_username`, `invalid_password`, `invalid_email`, `invalid_payload` | 参数格式错误，提示用户修正输入 |
| 401 | `unauthorized`, `invalid_credentials`, `missing_signature`, `invalid_signature`, `signature_expired`, `signature_replayed` | 鉴权或签名失败；登录失效时提示重新登录 |
| 404 | `invalid_redeem_code`, `article_not_found`, `target_not_found` | 兑换码不存在或目标资源不存在 |
| 409 | `username_taken`, `email_taken`, `sync_conflict`, `already_cheered_today`, `redeem_code_exhausted`, `redeem_code_already_used_by_user`, `transaction_owned_by_another_account` | 资源冲突、兑换码已用完或交易已绑定其他账号 |
| 410 | `redeem_code_revoked`, `redeem_code_expired` | 兑换码已作废或已过期 |
| 422 | `invalid_text`, `invalid_query`, `invalid_product_id`, `invalid_redeem_code_format` | 输入或商品/兑换码格式不合法 |
| 429 | `translate_disabled`, `quota_exceeded`, `user_quota_exceeded`, `rate_limited` | 翻译未开启、全局/个人分层日配额耗尽（`upgradeRequired: true` 引导升级 Pro）或单 IP 突发限流 |
| 502 | `upstream_translation_failed`, `empty_upstream_translation` | 上游翻译模型异常，可重试 |
| 504 | `upstream_translation_timeout` | 上游翻译超时（`retryable: true`），保留用户输入供一键重试 |

