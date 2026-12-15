# 旁译 iOS 客户端与服务端接口契约（V1.0 对齐版）

- **状态**：`已验证`（基础翻译与查词契约已与 `Sources/PangyiCore/API.swift`、`Translation.swift`、`Dictionary.swift` 完全对齐）
- **安全与隐私约定**：
  1. 仅通过 HTTPS 通信，客户端禁用重定向、本地 URL 缓存与 Cookie，严禁内置任何服务端管理密钥。
  2. 点击翻译或重新翻译才发送原文，输入和粘贴不会触发请求。句内点词另行确认，发送归一化俄语词元和最多 500 个 Unicode 标量的上下文。
  3. 服务端默认不持久化存储用户私人查询内容，不将其写入公开翻译记忆库或模型训练集。

## 1. 错误状态码与客户端映射（已实现）
- `200...299` -> 正常解码 JSON 响应
- `400 / 413 / 422` -> `ServiceError.invalidInput`（输入为空、超长或未在白名单内）
- `401 / 403` -> `ServiceError.authorization`（鉴权失败）
- `429` -> `ServiceError.quota`（单用户限流或全局免费额度今日已耗尽，前端诚实提示并停止增量请求）
- `408 / 504 / 524` 及客户端等待超时 -> `ServiceError.timeout`，保留输入，允许手动重试
- 其他 `500...599` -> `ServiceError.unavailable`（服务暂时不可用）

## 2. 双向翻译：`POST /v1/translate`
- **请求体**：
```json
{
  "text": "Мне нужно записаться к врачу.",
  "source": "ru",
  "target": "zh-Hans"
}
```
  - `source` / `target` 枚举值：`"zh-Hans"` | `"ru"`；单次上限 300 Unicode 标量。
- **成功响应（HTTP 200）**：
```json
{
  "translation": "我需要预约看医生。"
}
```

## 3. 词典与词形查询：`POST /v1/lookup`
- **请求体**：
```json
{
  "query": "врачу",
  "context": "Мне нужно записаться к врачу."
}
```
  - `context` 可选，普通词典查询省略。客户端发送前对 `query` 自动剥离 `U+0301` 重音符号并执行 NFC 规范化；单次上限 120 Unicode 标量。
- **成功响应（HTTP 200）**：
```json
{
  "entries": [
    {
      "id": "ruwikt_врач",
      "lemma": "врач",
      "stress": "врач",
      "gloss": "医生，医师",
      "forms": [
        { "surface": "врачу", "label": "与格单数" }
      ],
      "examples": [],
      "source": {
        "revisionURL": "https://ru.wiktionary.org/w/index.php?oldid=15077810",
        "licenseURL": "https://creativecommons.org/licenses/by-sa/4.0/"
      }
    }
  ]
}
```
  - 遇到歧义词（如 `стали`、`пила`、`замок`、`окна`）时，`entries` 按概率从高到低返回多个候选 `Lexeme`，客户端展示切换胶囊，不隐藏次选。
