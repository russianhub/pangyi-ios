# 旁译双端排行榜隐私策略与生产变更手册（iOS / Android / Cloudflare 统一后端）

最后更新：2026-12-20

## 1. 统一排行榜隐私规则（P0 强制）

所有公开排行榜（学习时长榜：今日 / 本周 / 本月 / 同站联赛 / 总学时；以及云端双端积分榜）统一遵循以下 7 条规则，并由后端单一权威模块 `backend/src/leaderboard_privacy.mjs` 强制执行：

1. **默认不上榜**：所有新注册用户默认 `leaderboard_public = 0`（`is_anonymous_on_board = 1`），不进入任何公开榜单。
2. **明确主动授权**：仅当用户主动进入「我的 → 隐私设置 → 公开参与学习排行榜」并在二次确认弹窗中确认后，客户端才调用 `PATCH /v1/privacy/leaderboard` 写入 `leaderboard_public = 1`。
3. **关闭立即隐藏**：用户关闭开关后，服务端立即更新状态并清理隐私缓存；所有榜单响应均携带 `Cache-Control: no-store, no-cache, must-revalidate, private` 与 `Pragma: no-cache`，不再公开展示该用户。
4. **个人学习记录不受影响**：隐藏排行仅限制公开可见性，个人专注时长、打卡热力图、积分、生词收藏、错题、阅读笔记及跨端同步完全照常记录与累加（`POST /v1/study/heartbeat` 与 `POST /v1/leaderboard/submit` 正常落库）。
5. **跨端与跨会话一致**：隐私状态持久化在 D1 `users.leaderboard_public`，登录、退出、切换设备或重装后从服务端同步，保持双端完全一致。
6. **历史账号默认隐藏**：无明确公开授权记录的历史账号，数据库迁移新增列默认值为 `leaderboard_public = 0`，不自动公开。
7. **读取失败默认隐藏（Fail-Closed）**：若数据库查询或隐私配置读取发生异常，服务端和客户端一律按「隐藏（`false`）」处理，禁止降级为公开。

## 2. 公开字段与严格私有字段边界

| 类别 | 允许在公开排行榜展示的字段 | 严禁公开的私有字段 |
|---|---|---|
| 公开资料 | `displayName`（公开昵称）、`avatarId`（俄式头像）、`studyGoal`（学习目标）、`mottoRu`（俄语座右铭）、西伯利亚站点、学习时长 / 积分 / 打卡统计、`platform` | `email`、`phone`、`username`（登录账号）、密码哈希、`token` / 会话 ID、`deviceId`、IP 地址、个人生词本/笔记/翻译原文 |

### 客户端统一入口与文案
- **入口**：`我的 → 隐私设置 → 公开参与学习排行榜`（默认关闭）
- **中文说明**：开启后，你的公开昵称、头像及相关学习成绩将显示在排行榜中。关闭后，你将从所有公开排行榜中隐藏，个人学习记录不受影响。
- **俄语文案**：Если включить эту настройку, ваше публичное имя, аватар и учебные результаты будут отображаться в рейтингах. После отключения вы скроетесь из всех открытых рейтингов, а личный прогресс обучения сохранится.
- **客户端保障**：提供公开资料预览；开启前二次确认；关闭后立即刷新双榜；网络异常时展示真实失败状态，绝不虚假提示成功；退出或切换账号时清空本机缓存与隐私状态。

## 3. 全面隐私排查结果（P0 / P1）

| 级别 | 发现项 | 修复状态 |
|---|---|---|
| **P0** | `/v1/leaderboard/top` 与 `/v1/leaderboard/submit` 直接查询 `leaderboard_scores`，未校验用户隐私状态导致隐藏用户昵称与统计泄露 | 已修复：SQL `INNER JOIN users` + `PUBLIC_LEADERBOARD_USER_SQL` 过滤，隐藏用户 `myRank: null` |
| **P0** | 建表与注册逻辑默认 `is_anonymous_on_board = 0`，新用户与历史用户默认公开 | 已修复：新增 `leaderboard_public INTEGER NOT NULL DEFAULT 0`，注册默认 `0` |
| **P0** | `DELETE /v1/arena/account` 引用未定义函数 `requireSession` 且遗漏清理 `leaderboard_scores` / `user_sync_snapshots` / `sessions` / `study_time_daily`，注销后公开资料残留 | 已修复：补全全表级联删除 + 新增 `POST /v1/auth/delete` 别名 |
| **P0** | `POST /v1/arena/cheer` 允许按 `userId` 给隐藏用户点赞并返回 `cheersReceived`，存在存在性与统计泄露 | 已修复：对隐藏目标返回 `404 target_not_found` |
| **P0** | `GET /v1/arena/leaderboard` 曾包含隐藏用户参与人数统计且缺少 `month` 维度 | 已修复：SQL 阶段排除隐藏用户，排名/分页/`totalLearners` 同步排除，补齐 `month` 榜 |
| **P1** | `authenticateRequest` 未核验 `jwt.sub` 是否仍存在于 `users`，已注销账号的未过期 JWT 仍可调用接口 | 已修复：每次鉴权核验 `users` 表存在性，注销后 JWT 立即失效 |
| **P1** | `getAuthSecret(env)` 仅读取 `AUTH_SECRET` 未读取 `AUTH_JWT_SECRET` | 已修复：优先读取 `AUTH_JWT_SECRET || AUTH_SECRET` |
| **P1** | 旧版客户端通过 `PATCH /v1/arena/profile` 传入 `isAnonymousOnBoard: false` 可能绕过显式授权 | 已修复：旧字段无法自动开启公开，仅显式 `leaderboardPublic: true` 可开启 |
| **P1** | 双端退出/注销/切换账号时未彻底清理本地隐私开关、同步授权与榜单缓存 | 已修复：iOS 与 Android 均已清空会话、同步状态、隐私开关与内存榜单 |
| **核查通过** | 后端日志泄露敏感信息排查（密码、Token、翻译原文、私人学习内容） | 未发现泄露 |

## 4. 生产环境迁移、缓存清理与回滚方案（需负责人确认后执行）

> **重要**：未经负责人明确确认，不得直接修改生产 D1 数据库或部署 `production` 环境。

### 4.1 迁移前备份
1. 通过 GitHub Actions `Test & Deploy Pangyi Cloudflare Worker`（`deploy-worker.yml`）选择 `environment=production`、`backup_before_migrate=true`、`apply_d1_schema=true`，或由负责人手动执行：
   ```bash
   npx wrangler d1 export pangyi-ru-dict --remote --output=backup-pre-privacy-migration.sql
   ```

### 4.2 幂等无损迁移步骤（禁止删除任何学习数据）
执行 `backend/migrations/0003_unified_leaderboard_privacy.sql`（通过 `backend/scripts/apply_safe_d1_migration.mjs` 幂等应用）：
- 为 `users` 新增列 `leaderboard_public INTEGER NOT NULL DEFAULT 0`（历史账号自动默认 `0` 隐藏，不删除任何学习时长、积分、收藏或同步快照）。
- 为 `users` 新增列 `leaderboard_public_updated_at TEXT`。
- 创建索引 `idx_users_leaderboard_public ON users(leaderboard_public)`。

### 4.3 缓存清理方案
- Worker 响应层已强制注入 `Cache-Control: no-store, no-cache, must-revalidate, private`、`Pragma: no-cache`、`Vary: Authorization`。
- 若 Cloudflare Zone 曾配置自定义边缘缓存规则，部署后在 Cloudflare Dashboard → Caching → Purge Cache 清理 `/v1/arena/leaderboard*`、`/v1/leaderboard/*`、`/v1/privacy/leaderboard*`。
- 客户端在用户关闭公开开关或切换/注销账号时立即清空本地榜单缓存并触发重拉。

### 4.4 回滚方案
1. **Worker 代码回滚**：在 Cloudflare Dashboard → Workers & Pages → `pangyi-ios-api` → Deployments 一键回滚至上一个稳定版本（或 `wrangler rollback`）。
2. **数据库兼容性**：`0003_unified_leaderboard_privacy.sql` 为纯增量列（`ADD COLUMN` + `CREATE INDEX`），旧版 Worker 可完全兼容新增列，**无需且禁止** `DROP TABLE` 或删除学习数据；如需回滚仅需回退 Worker 代码即可。
