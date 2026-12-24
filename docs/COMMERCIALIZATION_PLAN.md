# 旁译俄语（Pangyi）双端商业化总体方案与定价测算

> 适用范围：`pangyi-ios`（iOS App Store 国区 + 全球）与 `pangyi-android`（国内官网 APK / 国内应用商店 / 私域兑换码）
> 架构基准：共享 Cloudflare Worker + D1 后端，跨端统一账号与权益（`user_entitlements`）
> 最后更新：2026-12-24

---

## 1. 商业定位与变现模式：Freemium（免费获客 + Pro 订阅/买断 + 国内兑换码）

俄语学习属于**高粘性、强刚需、长周期**的垂直细分赛道（大学俄语四六级、俄语专四/专八、考研 202 俄语、ТРКИ 考级、留俄/中俄外贸）。单纯靠广告体验差且 eCPM 低；纯付费下载获客成本太高。因此采用 **Freemium（基础永久免费 + Pro 订阅与终身买断并行）**：

1. **免费层（口碑裂变底座）**：保留核心 21 万俄汉 / 9.8 万汉俄全离线词典与零基础学习能力，做到「无广告、无弹窗、飞行模式可用」，建立极强口碑与自然传播。
2. **Pro 付费层（高频提效与深度刚需）**：围绕「跨端无缝学习、在线翻译高配额、无限自定义 AI/词典引擎、全量进阶考级内容与数据导出」构建清晰的价值跃迁。
3. **双通道互补**：
   - **iOS 端**：100% 遵守 Apple App Store Guideline 3.1.1，使用原生 **StoreKit 2** 销售月度订阅、年度订阅与终身买断；符合 Apple Small Business Program（年收入 100 万美元以下仅 15% 抽成）。
   - **Android 国内端**：支持 **官方兑换码激活（`PY-XXXX-XXXX-XXXX`）**，通过小红书、B站、淘宝、微店、微信社群直接发卡变现，几乎 **0% 平台抽成**；且用户用同一旁译账号登录 iOS / Android 时，Pro 权益在云端 D1 自动互通。

---

## 2. Free vs Pro 权益切分矩阵

| 能力维度 | 免费版（Free） | 旁译 Pro 会员 | 商业化设计意图 |
|---|---|---|---|
| **21 万俄汉 + 9.8 万汉俄全离线词典** | 永久免费（含重音标注、原形反查） | 永久包含 | 核心口碑壁垒，保证 App Store 4.8+ 评分与自然获客 |
| **全离线词形变化表（6 格变格 / 变位）** | 永久免费（SQLite 形态 + 规则合成） | 永久包含 | 高频学习刚需，建立专业词典信任感 |
| **33 字母、核心语法、A1 词书、基础练习** | 永久免费 | 永久包含 | 覆盖零基础入坑期，零障碍体验产品完整度 |
| **在线智能翻译（`/v1/translate`）** | 10 次 / 天（登录账号）<br>5 次 / 天（游客） | **100 次 / 天**（优先配额） | 直接与服务器成本挂钩，高频阅读/外贸用户强付费点 |
| **快捷查词 Dock 自定义外部/AI 引擎** | 内置 6 格工具坞 + 最多 2 个自定义引擎 | **无上限自定义引擎** + 预设全开 | 深度查词用户（BKRS/Gramota/DeepL/AI 助记）核心提效点 |
| **跨端 8 域云同步（iOS ⇄ Android）** | 本地 JSON 备份 + 基础手动同步 | **全自动跨端双向同步与版本冲突合并** | 手机/平板/双机用户的核心留存锚点 |
| **高阶词书与考级专题（A2–B2 / 专四 / 考研 / ТРКИ / 留学）** | 体验章节 | **全量解锁 + 持续更新** | 考试刚需群体（考研/专四/ТРКИ）付费意愿最强 |
| **生词本 / 错题本批量导出（CSV / Anki / JSON）** | 单次小批量导出 | **无上限全量导出与多格式同步** | 重度背词与 Anki 用户强刚需 |
| **西伯利亚自习风云榜** | 完整参与（默认隐私隐藏） | **Pro 专属列车铭牌与特快徽章** | 社区荣誉感与复购/续费软激励 |

> **合规底线**：iOS 端付费墙严格遵循 Apple 3.1.1 / 3.1.2 规范——仅通过 Apple In-App Purchase 完成购买与恢复，不在 iOS 支付页引导跳转外部购码网站；所有订阅项明确标示周期、价格、自动续费取消方式，并直链隐私政策与服务条款。

---

## 3. 定价梯度与 SKU 编码规范

### 3.1 iOS App Store（StoreKit 2）SKU

| SKU Product ID | 类型 | 国区定价（CNY） | 全球定价（USD） | 定位与转化策略 |
|---|---|---|---|---|
| `com.russianhub.pangyi.ios.pro.monthly` | Auto-Renewable Subscription（1 个月） | ¥12 / 月 | \$2.99 / 月 | 低门槛尝鲜、价格锚点 |
| `com.russianhub.pangyi.ios.pro.yearly` | Auto-Renewable Subscription（1 年） | **¥68 / 年**（折合 ¥5.67/月） | **\$14.99 / 年** | **主推方案（立省 53%）**，可在 App Store Connect 配置 7 天免费试用 |
| `com.russianhub.pangyi.ios.pro.lifetime` | Non-Consumable（一次性买断） | **¥148 永久** | **\$29.99 永久** | 考研/专四/留学生高客单买断首选，快速回笼现金流 |

### 3.2 Android 国内兑换码 SKU（全端账号通用）

| Plan ID | 有效期 | 建议售价（CNY） | 渠道说明 |
|---|---|---|---|
| `pro_30d` | 30 天 | ¥12 | 体验卡 / 活动赠卡 |
| `pro_90d` | 90 天 | ¥28 | 考前冲刺季卡（专四/四六级/考研冲刺） |
| `pro_365d` | 365 天 | **¥68** | 年度主力卡（与 iOS 年卡同价） |
| `pro_lifetime` | 永久 | **¥148** | 终身买断卡（支持小红书/淘宝/微店/私域直售） |

- **叠加规则**：已有月卡/年卡的账号再次兑换时长卡，有效期在原到期时间基础上**自动顺延累加**；兑换终身卡直接升级为永久 `lifetime`。

---

## 4. API 成本、基础设施与盈亏平衡测算

### 4.1 单位成本测算（Unit Economics）

| 发展阶段 | DAU 规模 | 基础设施与翻译方案 | 月度固定成本 | 边际翻译成本 | 综合毛利率 |
|---|---|---|---|---|---|
| **冷启动期** | 0 – 1,000 | Cloudflare Workers Free + D1 Free + Workers AI Free（10,000 Neurons/天，全局 300 次/天硬熔断） | **¥0 / 月** | ¥0 | iOS ~85%<br>Android 兑换码 ~99% |
| **成长期** | 1,000 – 10,000 | Cloudflare Workers Paid（\$5/月）+ D1 Paid 按量 + Workers AI / DeepSeek 路由 | **约 ¥36 / 月** | 约 ¥0.0005–¥0.001 / 次<br>（单 Pro 用户月均 1,000 次 ≈ ¥0.5–¥1.0） | iOS ~75%+<br>Android ~90%+ |
| **规模期** | 10,000+ | Cloudflare Workers Paid + 独立翻译缓存层（高频句 KV 缓存）+ 按量翻译集群 | 约 ¥150–¥400 / 月 | 缓存命中后下降 40%+ | >78% |

### 4.2 盈亏平衡测算（以首年固定投入为准）

- **首年必要固定支出**：
  - Apple Developer Program 年费：\$99 / 年（约 ¥720 / 年）
  - 域名 + Cloudflare Pages 官网托管：约 ¥80 / 年（Pages 免费）
  - 软著登记（自行线上提交中国版权保护中心）：¥0（仓库已内置 3,000 行代码提取脚本）
  - 后端服务器（冷启动期 Cloudflare Free）：¥0 / 年
  - **首年合计硬成本：约 ¥800 / 年**
- **回本门槛**：
  - 按 iOS 年卡 ¥68（扣除 15% 抽成实收 ¥57.8）计算：仅需 **14 位年卡用户** 即可完全覆盖全年硬成本。
  - 按终身买断 ¥148（Android 直售实收 ¥148 / iOS 实收 ¥125.8）计算：仅需 **6–7 位终身买断用户** 即可当年回本。

---

## 5. 架构落地与数据安全防线

1. **后端单一事实来源（D1 `user_entitlements`）**：
   - `user_entitlements`：统一记录用户当前 `tier`（`free` / `pro`）、`plan_id`、`source`（`app_store` / `redeem_code` / `admin_grant`）、`status`、`expires_at`、`original_transaction_id`。
   - `redeem_codes` + `redeem_redemptions`：明文兑换码不落库，仅存 SHA-256 哈希与脱敏前缀（`PY-XXXX`）；采用 SQL 条件原子更新防并发超兑；支持单码单用或多用营销码、过期时间、随时吊销。
   - `entitlement_transactions`：幂等记录 iOS StoreKit 2 交易流水（`transaction_id` 唯一键），防止同一笔交易重复绑到多个账号。
   - `user_daily_usage`：按 `(user_id, day_utc, endpoint)` 原子计数，区分 Free（10 次/天）与 Pro（100 次/天）翻译配额，同时叠加原有 `daily_usage` 全局熔断防线。
2. **双端体验一致性**：
   - iOS 端：StoreKit 2 离线即可读取 Apple 签名交易（`Transaction.currentEntitlements`）即时解锁 Pro；联网登录后自动调用 `POST /v1/billing/ios/sync` 同步至云端，同账号 Android 端立即生效。
   - Android 端：离线读取本地持久化权益快照，联网调用 `GET /v1/billing/entitlement` 实时刷新；通过 `POST /v1/billing/redeem` 激活兑换码并立即刷新本地与云端状态。
3. **发码与运营工具链**：
   - 仓库内置 `backend/scripts/generate_redeem_codes.mjs`，可本地一键生成高熵兑换码 CSV（发卡密用）与对应 SHA-256 SQL（导入 D1 用），全程无需把明文卡密写入 Git 仓库。

---

## 6. 冷启动增长与上架执行清单

1. **App Store 上架闭环**：
   - 在 App Store Connect 创建 `Pangyi Pro` 订阅组及 3 个 SKU（月卡 / 年卡 / 终身买断）
   - 绑定隐私政策 URL、技术支持 URL 与用户协议 URL（由 `docs/site/` 托管至 GitHub Pages 或自有域名）
   - 使用 `App/Pangyi.storekit` 在 Xcode 完成沙盒购买、恢复购买与过期续费验证
2. **Android 国内发行闭环**：
   - 官网落地页（`docs/site/index.html`）提供签名 Release APK 直链下载 + 兑换码使用指南
   - 使用 `scripts/generate_copyright_code_doc.py` 生成软著材料并完成登记（用于华为/小米/OPPO/vivo/应用宝国内商店上架）
3. **垂直内容获客（0 投放预算）**：
   - 小红书 / B站 / 知乎发布「21 万全离线俄语词典 + 全词形六格变格 + 重音标注」实测短视频与图文，精准触达俄语专四、考研 202、ТРКИ、留俄学生群体
   - 首批 100 名种子用户赠送 30 天 Pro 兑换码换取真实反馈与 App Store 首波五星评价
