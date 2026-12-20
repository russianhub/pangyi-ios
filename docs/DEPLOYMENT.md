# 旁译双端构建、数据库迁移与部署手册

最后更新：2026-12-19

## 1. 环境隔离策略（0 元/月免费额度内）

| 环境 | Worker 名称 | D1 数据库名称 | `TRANSLATE_ENABLED` | `REQUIRE_CLIENT_SIGNATURE` | 部署方式 |
|---|---|---|---|---|---|
| 开发环境 (`dev`) | `pangyi-ios-api-dev` | `pangyi-ru-dict-dev` | `"true"`（便于联调） | `"true"` | 默认目标，手动触发 `workflow_dispatch` |
| 生产环境 (`production`) | `pangyi-ios-api` | `pangyi-ru-dict` (`5813dde1-5b77-42c3-9304-b465d8afc850`) | `"false"`（审批核验后开启） | `"true"` | **必须经过 GitHub Environment `production` 人工审批** |

> 隔离原则：严禁在开发/测试阶段将 `schema.sql` 直接作用于生产 D1 数据库；本 Worker 不共享也不修改「旁译听见」「俄语星球」「旁译 Windows」的任何资源。

## 2. GitHub Actions 自动化流水线

### 2.1 `pangyi-ios` 仓库
1. **`.github/workflows/ios.yml`**：
   - 触发：`push`（`main`, `cursor/**`, `feat/**`）、`pull_request`（`main`）、`workflow_dispatch`。
   - 步骤：Node 22 全量后端测试 (`node --test backend/tests/*.test.mjs`) → 词形评测门禁 → `swift test`（含 `CrossPlatformSyncV2Tests` 与 `APISignatureTests`）→ 无签名模拟器编译 → iOS Simulator UI 自动化测试 → 截图归档。
2. **`.github/workflows/build-unsigned-ipa.yml`**：
   - 触发：`push`（`main`）、`workflow_dispatch`。
   - 步骤：Release 编译 → 下载 `lexicon-v2` 离线词库 → PYV2 加密封包 → 输出 `Pangyi-iOS-IPA` 制品。
3. **`.github/workflows/deploy-worker.yml`**：
   - PR/Push（`backend/**`）：仅自动执行 `test-worker`（Node 22 全部 59 项测试），**绝不自动部署**。
   - 手动触发（`workflow_dispatch`）：默认选中 `dev`；选择 `production` 时进入 `environment: production` 审批门禁，强制先执行 D1 备份并上传 30 天制品，再执行增量迁移与生产部署。

### 2.2 `pangyi-android` 仓库
1. **`.github/workflows/android-ci.yml`**：
   - 触发：`push`（`main`, `feat/**`, `fix/**`）、`pull_request`（`main`）、`workflow_dispatch`。
   - 步骤：JDK 17 + Gradle 8.9 → `gradle testDebugUnitTest`（含 `PangyiRequestSignerTest` 与 `CrossPlatformSyncBridgeTest`）→ `gradle assembleDebug` → 失败时自动上传单测报告。
2. **`.github/workflows/build-android-apk.yml`**：
   - 自动下载 `lexicon-v2` 210K/98K 离线词库打包进 APK，运行单元测试后输出 `Pangyi-Android-APK` 制品。

## 3. 数据库迁移、备份与回退机制

### 3.1 首次初始化开发库（一次性人工操作）
```bash
cd backend
npx wrangler@4 d1 create pangyi-ru-dict-dev
# 将返回的 database_id 填入 backend/wrangler.toml 中 [env.dev] 的 d1_databases.database_id
```

### 3.2 迁移前备份
```bash
cd backend
bash scripts/backup_d1.sh dev        # 备份开发库至 backend/backups/
bash scripts/backup_d1.sh production # 备份生产库至 backend/backups/
```
CI 流水线在生产迁移前会自动运行 `backup_d1.sh production` 并将 `.sql` 快照上传为保留 30 天的 GitHub Artifact。

### 3.3 安全增量迁移（兼容旧库，不删表、不丢数据）
- 迁移脚本：`backend/migrations/0002_unified_accounts_and_sync_v2.sql`（纯增量 `CREATE TABLE IF NOT EXISTS` 与 `ALTER TABLE ADD COLUMN`）
- 兼容性审计脚本：`node backend/scripts/check_db_compat.mjs <sqlite-file> --apply`（本地 SQLite 预演验证，先补齐缺列再建索引）
- 远程执行：
  ```bash
  npx wrangler@4 d1 execute pangyi-ru-dict-dev --remote --env dev --file=./schema.sql
  ```

### 3.4 版本回退方案
1. **Worker 代码回退**：
   ```bash
   cd backend
   npx wrangler@4 deployments list --env production
   npx wrangler@4 rollback <deployment-id> --env production
   ```
2. **数据库回退**：
   - 本次 Sync v2 迁移为纯向后兼容的增量列（`revision`、`last_idempotency_key`、`device_id`、`client_updated_at` 等），旧版 Worker 可直接读取新表无需回滚表结构。
   - 若极端情况下需恢复数据，使用迁移前归档的 `d1-backup-production-<run_id>.sql` 通过 `wrangler d1 execute pangyi-ru-dict --remote --env production --file=<backup.sql>` 恢复（需负责人二次确认）。
