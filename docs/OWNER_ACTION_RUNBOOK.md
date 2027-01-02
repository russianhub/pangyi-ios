# 负责人与外部环境收口执行手册（OWNER_ACTION_RUNBOOK）

最后更新：2026-12-27

当前云端沙盒已完成全部可离线/纯 Node.js 执行的安全修复、引擎实现、语料校验与本地检查点提交：
- iOS / 后端隔离分支 `fix/p0-security-backup-and-translation-privacy`（基于 `07c1f7a`）
- Android 隔离分支 `feat/stage45-trade-workbench`（基于 `fbeafcb` / `v3.9.2`）
- 全量非 SQLite 回归：`node backend/scripts/run_sandbox_tests.mjs` → **`102/103` 通过**（唯一失败项为下述第 3 步待注册 Swift 文件）
- 任务总表 `docs/GEMINI_1080.tsv`（1,080 项）：`已验证` **80** / `已实现未测` **911** / `当前受阻` **74** / `待开发` **15**（仅独立官网仓库 `I05`）/ `待核对` **0**

---

## 1. 止损与凭据（仅负责人可操作）
1. 确认存在可恢复的离机加密 D1 备份后，在 GitHub Actions 后台手动删除剩余 **4 个未过期生产数据库备份制品**（`A01-01/13`）。
2. 评估是否轮换 `AUTH_JWT_SECRET`（及同步评估受影响的活跃会话策略）。
3. 确认是否保留未改动的 `/home/spark/.android/analytics.settings`。

## 2. 推送分支与 Cloudflare Worker 发布
```bash
# iOS / 后端分支（推送前复核 git log -n 5）
git push -u origin fix/p0-security-backup-and-translation-privacy

# Android 分支
git push -u origin feat/stage45-trade-workbench
```
合并并发布前确认：
- `backend/wrangler.toml` 中 `TRANSLATE_CACHE_ENABLED` 在 `dev` / `production` 均为 `"false"`。
- 将 `pangyi-ru-dict-dev` 占位 ID `00000000-0000-0000-0000-000000000000` 替换为真实开发 D1 ID（`A04-04`）。
- 在 Worker Secrets 中配置苹果官方 Apple Root CA – G3 的 SHA-256 指纹：`APPLE_ROOT_CA_SHA256`。
- 评估是否对线上库执行历史缓存清理：`DELETE FROM translation_cache;`（`A02-08`）。

## 3. macOS/Xcode 与 Android 真机收口
1. 在 macOS/Xcode 中将 `App/Assist/TradeWorkbenchView.swift` 注册至 `Pangyi.xcodeproj/project.pbxproj` 与 `PangyiVault`，消除唯一非 SQLite 失败项 `batch_n_audit.test.mjs`。
2. 挂接双端新模块 UI 入口，构建最新无签名 IPA 与 Android APK。
3. 真机完成 VoiceOver / TalkBack、动态字体、小屏、相机 OCR、麦克风录音、桌面小组件与八域跨端同步验收（`A08-01/08` 及 `B/H` 批次 `当前受阻` 项）。

## 4. Node 22+ 补跑 5 套 `node:sqlite` 测试与形态评测
```bash
node --test \
  backend/tests/auth_arena.test.mjs \
  backend/tests/billing.test.mjs \
  backend/tests/leaderboard_privacy.test.mjs \
  backend/tests/unified_cross_platform.test.mjs \
  backend/tests/worker.test.mjs
node backend/scripts/eval_morphology.mjs
```
