# 旁译 iOS 零预算与共享免费额度防击穿规范

- **状态**：`已验证`（项目负责人提供的 2026-12-10 Cloudflare 控制台快照，部署前须复查当日余量）
- **预算硬约束**：新增云服务支出 **0 元/月**，维持 `Workers Free` 免费套餐（超额自动拦截而不扣费），严禁挤占 `pangyi-listen`（旁译听见）与俄语星球现有资源。

## 1. 共享资源核查表（2026-12-10 实测）
| 基础设施 | 当前共享方 | 免费套餐上限 | 控制台记录 | 旁译 iOS 安全硬上限 | 状态 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Cloudflare Workers | `pangyi-listen` | 100,000 请求/天（Free 套餐） | 约 4 请求/天 | 查词 ≤ 5,000 次/天，翻译 ≤ 300 次/天，入口请求另受账号限额约束 | `已验证` |
| Cloudflare Workers AI | `pangyi-listen` | 10,000 Neurons/天 | 当日 0 / 10,000 Neurons | ≤ 300 次模型调用/天，Neurons 实际占用待测 | `已验证`（账号快照） |
| Cloudflare D1 | `pangyi-listen` | 单库 500 MB / 账号总计 5 GB / 每日 500 万行读、10 万行写 / 10 库 | 40.96 kB / 0 行读 / 1 库 | 独立库 `pangyi-ru-dict`，词表只读，配额计数写入 | `已验证` |
| Supabase | `pangyi-listen` + 俄语星球 | 500 MB 库 / 2 GB 带宽 | 暂不接入 | 首版纯本地收藏（0 占用） | `暂缓接入` |

## 2. 防击穿四道防线
1. **独立隔离库与模型绑定**：开发 Worker 配置已绑定独立 D1 数据库 `pangyi-ru-dict`。翻译默认关闭，启用后使用 `@cf/meta/m2m100-1.2b`，缺少 D1 配额存储时拒绝调用模型。
2. **客户端防重与确认**：翻译按钮明示原文将联网发送，点击一次提交，在途可取消，超时不自动重发。点词查询单独确认；俄语朗读 100% 走系统原生 `AVSpeechSynthesizer`（零网络消耗）；分词与去重音 100% 本地完成。
3. **服务端全局硬熔断**：当每日查询达到 `5,000` 次或翻译达到 `300` 次时，服务端在调用模型前直接返回 `HTTP 429`（触发客户端 `ServiceError.quota`），零增量上游调用。
4. **私有查询零落盘**：服务端不记录任何用户输入的查询与翻译文本，不写入公开翻译记忆库。

Workers AI 按输入与输出 token 折算 Neurons。300 次调用是次数上限，所占免费额度比例须以隔离验收的实测用量为准。 [Workers AI 计费](https://developers.cloudflare.com/workers-ai/platform/pricing/) · [D1 免费额度](https://developers.cloudflare.com/d1/platform/pricing/) · [D1 容量限制](https://developers.cloudflare.com/d1/platform/limits/)
