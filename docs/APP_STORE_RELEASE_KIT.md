# 旁译俄语 · Pangyi — App Store 正式上架与软件著作权登记指南

## 1. App Store Connect 元数据（简体中文 / 俄语）

- **App 名称（30 字符内）**：`旁译俄语 - 21万离线词典与AI跟读`
- **副标题（30 字符内）**：`俄语查词变格·艾宾浩斯背词·自习榜`
- **主类别**：教育（Education） / **副类别**：参考（Reference）
- **年龄分级**：4+
- **版权字段**：`© 2026 旁译俄语 · Pangyi`
- **关键词（100 字符内）**：`俄语,俄语词典,俄语翻译,俄语学习,俄语背单词,变格变位,ТРКИ,俄语专四,俄语考研,离线词典,西伯利亚自习`

### 宣传语（Promotional Text）
内置 21 万+ 俄汉/汉俄全离线词典与 33 字母系统课程，无网秒查重音与六格变格；搭配艾宾浩斯智能复习与西伯利亚自习风云榜，让俄语学习真正高效上瘾。

### 应用简介（Description）
**旁译俄语 · Pangyi** 是专为中文俄语学习者打造的旗舰级离线俄语词典与全链路学习工具：
- **21 万+ 预装离线大词典**：安装包内置俄汉、汉俄双语深度词库，支持重音标注、名词六格变格、动词完成体/未完成体变位与原形反查，飞行模式也能毫秒级查词。
- **零基础到 ТРКИ 考级课程体系**：覆盖 33 个俄语字母拼读、核心语法精讲、分级词书（A1–B2 / 专四 / 考研 / 商务）、双语精读文章与听说口语跟读评测。
- **科学艾宾浩斯复习与错题本**：智能安排每日复习队列，支持自定义词书、收藏夹与闪卡听写。
- **西伯利亚自习风云榜**：防挂机有效学习计时，搭乘西伯利亚铁路一路解锁段位站点，与全球俄语学习者互相加油。
- **隐私优先设计**：录音与口语识别完全在设备端离线完成，绝不上传原始语音；支持游客模式与一键永久注销账号。

---

## 2. 苹果审核备注（App Review Notes）

> **Review Notes (Paste directly into App Store Connect)**:
> 1. **Guest Mode & Offline First**: All core features (210K+ offline Russian-Chinese dictionary, alphabet, grammar, wordbooks, reading, and flashcards) work immediately without registration or sign-in.
> 2. **Optional Account & In-App Deletion (Guideline 5.1.1(v))**: Users may optionally create a Pangyi account in the "我的 / Profile" tab to join the study-time leaderboard. Registered users can permanently delete their account and all associated data directly inside the app under **我的 → 永久注销账号 (Profile → Delete Account Permanently)**.
> 3. **On-Device Speech & Privacy**: Microphone and Speech Recognition permissions are used strictly with `requiresOnDeviceRecognition = true` for Russian pronunciation practice. Audio is never uploaded.
> 4. **Encryption Compliance**: `ITSAppUsesNonExemptEncryption = false`. The app uses only standard Apple `CryptoKit` / HTTPS for authentication, API request integrity, and local bundled data protection (exempt under EAR Category 5 Part 2).

---

## 3. 隐私政策摘要（可直接托管至官网 / GitHub Pages）

- **不追踪用户**：不接入任何第三方广告 SDK，不进行跨 App 追踪（`NSPrivacyTracking = false`）。
- **语音数据零上传**：麦克风与语音识别仅在 iOS 本地完成。
- **账号数据最小化与可删除**：注册仅需用户名与密码（邮箱选填），密码经加盐哈希处理；用户可随时在 App 内「我的 → 永久注销账号」永久删除云端与本地账号数据。
- **开源词典合规署名**：部分基础开放词条源自 Wiktionary / Wiktextract（CC BY-SA 4.0）与 OpenCorpora / UniMorph（CC BY-SA 3.0）；程序源代码、UI/交互设计、自研课程编排与加密索引均归 **旁译俄语 · Pangyi** 独立享有著作权。

---

## 4. 中国软件著作权（软著）鉴别材料生成

运行仓库内置脚本即可一键提取符合中国版权保护中心规范（每页 50 行、前 30 页 + 后 30 页共 3000 行核心自研 Swift/JS 源码）的鉴别材料：

```bash
python3 scripts/generate_copyright_code_doc.py --output Pangyi_V1.0_软著源程序鉴别材料.txt
```

---

## 5. StoreKit 2 商业化内购配置（App Store Connect）

在 App Store Connect → 你的 App →「订阅」与「App 内购买项目」中创建以下 3 个商品（与仓库内置 `App/Pangyi.storekit` 与后端 `backend/src/billing.mjs` 100% 一致）：

| Product ID | 类型 | 订阅组 | 推荐定价（CNY / USD） |
| --- | --- | --- | --- |
| `com.russianhub.pangyi.ios.pro.monthly` | Auto-Renewable Subscription（1 个月） | `Pangyi Pro` | ¥12 / \$2.99 |
| `com.russianhub.pangyi.ios.pro.yearly` | Auto-Renewable Subscription（1 年，可配 7 天免费试用） | `Pangyi Pro` | ¥68 / \$14.99 |
| `com.russianhub.pangyi.ios.pro.lifetime` | Non-Consumable（一次性买断） | — | ¥148 / \$29.99 |

### App Store 托管 URL（在仓库 Settings → Pages 开启 `docs/site` 或部署至 Cloudflare Pages）
- **官网 / 营销 URL**：`https://russianhub.github.io/pangyi-ios/`
- **隐私政策 URL**：`https://russianhub.github.io/pangyi-ios/privacy.html`
- **服务条款（EULA）URL**：`https://russianhub.github.io/pangyi-ios/terms.html`
- **技术支持 URL**：`https://russianhub.github.io/pangyi-ios/support.html`

### 补充审核备注（Guideline 3.1.1 & 3.1.2）
> 5. **In-App Purchases & Subscriptions**: Pangyi offers optional Pro subscriptions (Monthly / Yearly) and a Lifetime Non-Consumable unlock via StoreKit 2 under **我的 → 旁译 Pro 会员中心**. All subscription terms, pricing, auto-renewal disclosures, Restore Purchases, Privacy Policy, and Terms of Service links are clearly displayed on the paywall.

---

## 6. Android 国内渠道与兑换码运营清单

1. **生成线上兑换码批次**（不把明文卡密入库）：
   ```bash
   node backend/scripts/generate_redeem_codes.mjs --plan pro_365d --count 50 --batch launch_2026 --sql-out /tmp/codes.sql --csv-out /tmp/codes.csv
   ```
2. **导入哈希 SQL 至 Cloudflare D1**：
   ```bash
   npx wrangler@4 d1 execute pangyi-ru-dict --remote --file=/tmp/codes.sql
   ```
3. **国内商店上架前置**：
   - 使用上述脚本完成软著登记（华为、小米、OPPO、vivo、应用宝必需）
   - 若面向大陆商店分发，按工信部要求完成 App ICP 备案并签署 Release keystore APK

