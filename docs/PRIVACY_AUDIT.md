# 旁译翻译缓存隐私审计报告（指令 #005.2）

审计日期：2026-12-26（基线：`pangyi-ios` `origin/main` `07c1f7a`）
工作分支（本地修复未推送/未部署）：`fix/p0-security-backup-and-translation-privacy`

## 1. 风险背景

原线上配置与代码（`07c1f7a`）存在翻译隐私风险：
- `backend/wrangler.toml` 在开发环境 `[vars]`（第 9 行）和生产环境 `[env.production.vars]`（第 38 行）均默认设置了 `TRANSLATE_CACHE_ENABLED = "true"`。
- `backend/src/worker.mjs` 将译文直接明文写入 D1 `translation_cache` 表；即使原文使用哈希作为键，**译文正文仍可能包含姓名、身份证号、护照号、合同条款、报价单、电话、邮箱或私聊内容**。
- 原实现缺少敏感内容准入过滤、缓存 TTL 过期机制和 D1 行数上限清理。

## 2. 本地已完成的修复

### 2.1 默认关闭持久化翻译缓存
- `backend/wrangler.toml`：将开发环境 `[vars]` 与生产环境 `[env.production.vars]` 中的 `TRANSLATE_CACHE_ENABLED` 均改为 `"false"`。

### 2.2 纵深防御（即使未来显式开启缓存）
在 `backend/src/worker.mjs` 中新增并导出 `isSafeForPublicTranslationCache(sourceText, translatedText)` 与缓存生命周期治理：
- **长度与换行限制**：仅允许单行、短文本进入公共缓存（原文 `<= 40` 字符、译文 `<= 120` 字符，禁止 `\r` / `\n`）。
- **敏感内容拦截**：通过正则拦截邮箱、URL、5 位及以上连续数字（覆盖电话、证件号、银行卡、订单号等）以及中/俄/英敏感关键词（如 `合同/协议/违约/身份证/护照/密码/验证码/电话/银行卡/报价单`、`договор/контракт/паспорт/снилс/инн`、`password/contract/invoice/token` 等）。
- **私密文本旁路**：未通过校验的请求绕过内存缓存与 D1 缓存，并返回响应头 `X-Pangyi-Translate-Cache: BYPASS-PRIVATE`，确保 `0` 次 D1 写入与 `0` 条内存缓存驻留。
- **TTL 与自动裁剪**：新增可配置 `TRANSLATE_CACHE_TTL_DAYS`（默认 `7` 天，上限 `30` 天），支持内存过期、读取时 TTL 过滤，并在写入 D1 时顺带清理过期行及超上限旧行（`MAX_DB_TRANSLATION_CACHE_ROWS = 5000` / `TRANSLATE_CACHE_MAX_ROWS`）。

### 2.3 日志核查
- `backend/src/` 全目录检索 `console.*` 结果为 `0` 处，服务端不会将翻译原文或译文打印至控制台日志。

## 3. 验证结果
- `node --test backend/tests/p0_security_privacy.test.mjs`：**5/5 通过**，覆盖：
  1. `isSafeForPublicTranslationCache` 对短通用词放行与对敏感文本/PII/长文本/换行拦截。
  2. `/v1/translate` 对私密文本返回 `BYPASS-PRIVATE`（0 D1 写入、0 内存条目）。
  3. `backend/wrangler.toml` 开发与生产环境默认关闭 `TRANSLATE_CACHE_ENABLED`。
  4. `.github/workflows/deploy-worker.yml` 无明文 SQL 制品上传。
  5. `backend/scripts/backup_d1.sh` 权限与加密加固。
- Node 18 非 SQLite 套件汇总：**12/12 通过**。

## 4. 需负责人确认与执行的线上动作
1. **授权部署 Worker**：只有将修复后的 `wrangler.toml` 与 `worker.mjs` 部署至生产环境，线上才会停止继续向 `translation_cache` 写入明文译文。
2. **历史 `translation_cache` 数据评估与清理**：请负责人在确认无需保留或已评估合规要求后，检查生产 D1 `translation_cache` 表当前行数与内容风险，并决定是否执行一次性清空（`DELETE FROM translation_cache;`）。本工作区未直接连接或修改生产 D1。
3. **隐私政策文案同步**：待线上关闭与历史清理方案敲定后，同步更新 `docs/PRIVACY.md` 与双端商店隐私披露说明，明确“默认不持久化用户翻译正文；仅短通用词在未来开启公共缓存时受 TTL 与上限约束”。
4. **节点版本补验**：当前沙盒为 `node v18.20.4`，依赖 `node:sqlite` 的完整后端测试套件需在 Node 22 环境（如 GitHub Actions）复跑确认。
