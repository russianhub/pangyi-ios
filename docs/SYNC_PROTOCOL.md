# 旁译双端数据互通协议（Sync v2）

最后更新：2026-12-19

## 1. 隐私与显式授权原则

- **默认关闭**：新安装或未开启同步开关的设备不会自动上传任何学习数据（`cloudSyncAuthorized` 默认 `false`）。
- **明确授权**：iOS（`LocalSyncDemoView`）与 Android（`AccountAndRankingScreen`）均提供独立授权开关，明确告知同步涵盖的 8 类数据域；未开启前所有上传/双向同步按钮禁用。
- **零额外云成本**：同步快照持久化于 Cloudflare D1 `cloud_sync_snapshots` 表，单快照上限 2 MB。

## 2. 统一数据结构（Schema v2 · 覆盖 8 大数据域）

`PangyiUnifiedSyncV2` JSON 在 iOS (`CrossPlatformSyncV2.swift`) 与 Android (`CrossPlatformSyncBridge.kt`) 中保持字段名与语义 100% 对齐：

| # | 数据域 | JSON 字段 | 合并策略（Conflict Resolution） |
|---|---|---|---|
| 1 | 账号与个人资料 | `profile` (`displayName`, `avatarId`, `studyGoal`, `mottoRu`, `isAnonymousOnBoard`, `updatedAtISO`) | LWW（比较 `updatedAtISO` 较新者胜出，空值不覆盖非空值） |
| 2 | 生词本与收藏例句 | `savedWords[]`, `favoriteSentences[]` | 按规范化词干/俄文文本去重合并；若存在更新时间戳的删除墓碑则移除 |
| 3 | 词书及学习进度 | `wordbookProgress[bookId]` (`learnedIds`, `masteredIds`, `lastIndex`) | `learnedIds`/`masteredIds` 取并集，`lastIndex` 取最大值 |
| 4 | 间隔复习记录（SRS） | `savedWords[].stage`, `nextReviewEpochDay`, `correctCount`, `wrongCount` | 各数值字段取最大值，避免双端切换导致复习进度回退 |
| 5 | 错题本及考试成绩 | `examWrongIds[]`, `examScores[]` | 错题 ID 取并集并过滤墓碑；考试成绩按 `examId#completedAtISO` 去重保留最高分 |
| 6 | 阅读进度及笔记 | `readingProgress[articleId]`, `readingNotes[]` | 阅读百分比取最大值、`completed` 取逻辑或；笔记按 `id` LWW 合并并尊重墓碑 |
| 7 | 学习时长、打卡、成就 | `studyHeatmap`, `checkInDates[]`, `focusDailySeconds`, `focusTotalSeconds`, `unlockedAchievements[]` | 每日热力图与每日专注秒数取最大值；打卡日期与成就取并集；总时长不低于每日之和 |
| 8 | 排行榜与学习目标 | `goals` (`dailyReviewGoal`, `ebbinghausIntensity`, `leaderboardScore`, `updatedAtISO`) | 目标按 `updatedAtISO` LWW 合并；排行榜积分取最大值 |

## 3. 冲突控制、幂等提交与删除同步

### 3.1 乐观锁冲突检测（`baseRevision`）
1. 每次成功同步后，客户端持久化服务端返回的 `revision`（单调递增整数）。
2. 客户端推送 `/v1/sync/push` 时携带 `baseRevision`。
3. 若服务端当前版本 `currentRevision != baseRevision`，服务端拒绝覆盖并返回 **HTTP 409**：
   ```json
   {
     "error": "sync_conflict",
     "serverRevision": 5,
     "serverUpdatedAt": "2026-12-19T12:00:00.000Z",
     "serverSchemaVersion": 2,
     "serverPlatform": "ios",
     "serverPayloadJson": "{...}"
   }
   ```
4. 客户端收到 `409` 后自动将 `serverPayloadJson` 与本地快照执行确定性合并，更新本地 `revision = serverRevision`，再以新的 `baseRevision` 与新的 `idempotencyKey` 自动重试推送一次。

### 3.2 重复提交防重（`idempotencyKey`）
- 每次推送携带唯一 `idempotencyKey`（如 `ios-smart-<uuid>` / `android-smart-<uuid>`）。
- 服务端在 `cloud_sync_snapshots.last_idempotency_key` 记录最近一次成功写入的幂等键；若重试请求携带相同 `idempotencyKey`，服务端直接返回 `200 { ok: true, deduplicated: true, revision }`，不会重复递增版本号或覆盖数据。

### 3.3 删除同步（Tombstones 墓碑）
- `tombstones` 包含 `vocab`、`sentences`、`notes`、`examWrong` 四个数组，每条记录含 `{ id, deletedAtISO }`。
- 当用户在任一端删除生词/例句/笔记/错题时，写入带当前 ISO 时间戳的墓碑。
- 合并时若 `deletedAtISO >= item.updatedAtISO`，该条目从合并结果中移除；若用户后续重新收藏该词（`item.updatedAtISO > deletedAtISO`），条目自动复活。

### 3.4 账号切换隔离
- 客户端本地记录 `lastSyncedUserId`。
- 切换账号登录后，若 `currentUserId != lastSyncedUserId`：
  - UI 明确弹出账号切换提示；
  - 推送时自动忽略旧账号的 `baseRevision`，先拉取新账号云端快照完成合并，再写入新账号 `lastSyncedUserId` 与新 `revision`。

### 3.5 旧版本兼容（v1 ↔ v2）
- 服务端 `sync/push` 兼容 `schemaVersion: 1` 与 `2`，且在旧表结构（尚未执行 v2 迁移）下自动降级为 v1 读写。
- iOS 与 Android 客户端拉取快照时均能自动识别 `unified-v2`、`ios-v1`（`LocalBackupBundle`）和 `android-v1`（`savedVocab` / `studyHeatmap`）格式，平滑升级无损迁移。
