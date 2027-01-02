# 双端内测与商店准备资料包（I07 就绪稿）

最后更新：2026-12-28（全部参数均直接取自仓库配置，零无来源准确率/排名承诺）

## 1. 支持版本与设备（`I07-01`）
- **iOS**：Bundle ID `com.russianhub.pangyi.ios`；`MARKETING_VERSION = 0.1.0` / `CURRENT_PROJECT_VERSION = 1`；最低系统 **iOS 17.0**（`IPHONEOS_DEPLOYMENT_TARGET = "17.0"`）；设备族 **iPhone**（`TARGETED_DEVICE_FAMILY = "1"`）；Swift `5.0`。
- **Android**：`minSdk = 26`（Android 8.0+）；`targetSdk = 35`；`compileSdk = 35`；`versionCode = 29`；`versionName = "3.9.2-pro-flagship"`。

## 2. 简中与俄语真实功能短描述（`I07-02` / `I07-04`）
- **简体中文（短描述）**：面向中俄学习与经贸沟通的离线优先工具，提供俄语词典查询、重音标注、语法词形练习、听力阅读与外贸报价模板，支持本地收藏与可选云端同步。
- **Русский (короткое описание)**: Инструмент с приоритетом офлайн-режима для изучения русского и китайского языков и делового общения: словарь, ударения, упражнения по грамматике, аудирование, чтение и шаблоны коммерческих предложений.
- **承诺审查清单**：不包含任何未经证实的翻译准确率百分比、排名声明或官方考试授权暗示（TRKI 练习包为原创非官方备考题）。

## 3. 实际网络接口与数据披露核对（`I07-05`）
`backend/src/worker.mjs` 实际路由（18 条）：
- 静态离线可替代课程与词库：`/v1/alphabet`、`/v1/assist`、`/v1/exams`、`/v1/grammar`、`/v1/lexicon`、`/v1/listening`、`/v1/morphology`、`/v1/reading/article`、`/v1/reading/list`、`/v1/reading/news`、`/v1/resources`、`/v1/speaking`、`/v1/wordbooks`
- 动态/账号/安全：`/v1/health`、`/v1/lookup`、`/v1/security/challenge`、`/v1/sync/push`、`/v1/translate`
- **隐私策略基线**：
  - `App/PrivacyInfo.xcprivacy` 已存在且包含 `NSPrivacyTracking`、`NSPrivacyCollectedDataTypes`、`NSPrivacyAccessedAPITypes` 声明。
  - `TRANSLATE_CACHE_ENABLED` 默认关闭；含手机号、邮箱、证件号、报价或合同条款的私人文本禁止进入公共翻译缓存。
  - 账户数据删除入口无需先购买会员。
  - 真实收费开关默认保持关闭；`backend/src/apple_jws.mjs` 仅用于 StoreKit 2 JWS `x5c` 校验，**严禁**将 App Attest 根证书误配为 `APPLE_ROOT_CA_SHA256`。

## 4. 无个人信息真机截图采集清单（`I07-03`）
待 Codex / 负责人在真机完成以下 5 张无个人资料截图：
1. 首页查词与重音展示（使用示例词 `за́мок` / `замо́к`）
2. 词解卡与句内点词（使用内置原创例句，不含用户剪切板内容）
3. 词汇复习与水平摸底（零个人邮箱/昵称露出）
4. 外贸报价单与合同风险提示（使用占位测试品名，不含真实客户信息）
5. 个人中心与隐私/删除数据说明页（展示免费删除入口）
