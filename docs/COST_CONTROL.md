# 旁译零预算与共享免费额度防击穿规范

- **最后更新**：2026-12-26（对齐 `pangyi-ios` `07c1f7a` / `pangyi-android` `fbeafcb` 与本地 P0 安全分支）
- **预算硬约束**：新增云服务支出 **0 元/月**，维持 Cloudflare `Workers Free` 免费套餐（超额自动拦截而不扣费），严禁挤占 `pangyi-listen`（旁译听见）、`俄语星球` 与 `旁译 Windows` 现有资源。

## 1. 共享资源核查表
| 基础设施 | 当前共享方 | 免费套餐上限 | 旁译安全硬上限 | 状态 |
| :--- | :--- | :--- | :--- | :--- |
| Cloudflare Workers | `pangyi-listen` | 100,000 请求/天（Free 套餐） | 查词 ≤ 5,000 次/天，翻译全局 ≤ 300 次/天 | `已验证`（2026-12-10 快照，部署前须复查当日余量） |
| Cloudflare Workers AI | `pangyi-listen` | 10,000 Neurons/天 | ≤ 300 次模型调用/天（`@cf/meta/m2m100-1.2b`） | `已验证`（账号快照，实际 Neurons 占用持续监控） |
| Cloudflare D1 | `pangyi-listen` | 单库 500 MB / 账号总计 5 GB / 每日 500 万行读、10 万行写 | 独立库隔离（`pangyi-ru-dict-dev` / `pangyi-ru-dict`） | `已验证` |
| GitHub Actions 制品 | 公开仓库 | 免费额度 | 严禁上传明文 SQL；可选加密备份仅保留 `7` 天且默认关闭 | `本地已整改`（P0-5.1） |
| Supabase | `pangyi-listen` + 俄语星球 | 500 MB 库 / 2 GB 带宽 | 不接入 | `暂缓接入` |

## 2. 商业化翻译分层额度（与 `backend/src/billing.mjs` 对齐）
| 档位 | 默认每日在线翻译上限 | 全局硬熔断 | 说明 |
|---|---|---|---|
| **免费用户（Free）** | **10 次/天** | **300 次/天** | 超额返回 `429 user_quota_exceeded` + `upgradeRequired: true` |
| **Pro 会员** | **100 次/天** | **300 次/天** | 优先保障付费用户配额，仍受全局 300 次硬上限保护以防击穿免费 AI 额度 |

## 3. 防击穿与隐私并重防线
1. **独立隔离库与模型绑定**：开发（`pangyi-ru-dict-dev`）与生产（`pangyi-ru-dict`）库隔离；缺少 D1 配额存储时拒绝调用模型。
2. **本地能力优先（零云成本）**：210K+98K 离线 SQLite 词典、离线词形拆解、分词/去重音、系统原生 TTS（`AVSpeechSynthesizer` / Android TTS）、Anki/CSV 导出全部 100% 本地运行。
3. **全局硬熔断与超额拦截**：每日全局达到 `300` 次翻译或 `5,000` 次查词时，服务端直接返回 `HTTP 429`，零增量上游调用。
4. **隐私优先的缓存策略（P0-5.2）**：本地已将 `TRANSLATE_CACHE_ENABLED` 在开发与生产环境默认改为 `"false"`。未来即使为节约 Neurons 而显式开启，也仅允许单行短通用词进入公共缓存，并受敏感词拦截、`7` 天默认 TTL 与 `5,000` 行上限约束。
5. **不接入收费第三方云 API**：不引入付费 ASR、OCR 或外部 LLM 默认计费通道。

参考：[Workers AI 计费](https://developers.cloudflare.com/workers-ai/platform/pricing/) · [D1 免费额度](https://developers.cloudflare.com/d1/platform/pricing/) · [D1 容量限制](https://developers.cloudflare.com/d1/platform/limits/)
