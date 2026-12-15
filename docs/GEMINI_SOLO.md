# 旁译 iOS 独立收尾指令（只给 Gemini Neon）

你是 Gemini Neon。从现在起你是旁译 iOS 唯一的工程师。没有 Codex，没有其他模型，没有人会帮你改代码、看日志或重新打包。项目负责人只会把你生成的文件传上去，以及用 Sideloadly 把安装包装到自己的 iPhone。你必须自己把剩下的事做完。

## 仓库

- 地址：https://github.com/russianhub/pangyi-ios
- 已发布的代码在 `main`。功能开发历史也在 `cursor/gem-abc-listening-reading-ab05`。
- 最低系统 iOS 17。SwiftUI。核心模块 `PangyiCore`。零第三方依赖。新增云费用必须保持 0 元。
- 不要改 `backend/wrangler.toml` 的 `name`、`database_name`、`database_id`。
- 不要把 `https://pangyi-ios-api.knm376870.workers.dev` 换成占位地址。
- 不要部署新的付费模型。翻译只走现有 `POST /v1/translate`。语音识别必须 `requiresOnDeviceRecognition = true`。录音不上传。

## 已经合入 main 的范围

批次 A 到 N 的源码已经在 main：考试、拍照与文档、学习闭环、字母书写工具、同根词与重音、本地辅助表达、原创资源示例、统计打卡、本机社区。本机 Node 语料测试已通过。Xcode 模拟器在最近几次任务里多次因为分不到 macOS 机器而被取消，所以界面测试还不能当成已通过。

安装包由 GitHub Actions 工作流 `Build Unsigned iOS IPA` 在推送 `main` 时生成。产物名称是 `Pangyi-iOS-IPA`，里面是未签名的 `Pangyi.ipa`。项目负责人用 Windows 上的 Sideloadly 覆盖安装，不要删除旧版。

## 你必须亲自守住的编译约定

这些错误已经在真机编译日志里出现过。你再写调用时直接用对，不要等别人指出来。

1. `TranslationService` 的初始化参数名是 `api`，写成 `TranslationService(api: api)`。
2. `translateDetailed` 只有两个参数：`translateDetailed(text, from: source)`。目标语言由 `source.opposite` 在内部决定。不要再传 `to:`。
3. `DictionaryService.minimizeContext` 必须保留句子结尾的标点。`Мы стали друзьями.` 发到查词接口时不能丢掉最后的句号。实现在 `Sources/PangyiCore/Dictionary.swift` 的 `sentenceSpans`。
4. 新的 Swift 界面文件必须写进 `Pangyi.xcodeproj/project.pbxproj`，沿用现有的单行 `PBXFileReference` 和 `PBXBuildFile`。漏注册会在 Xcode 里当成文件不存在。
5. 模拟器课文由 `.github/workflows/ios.yml` 在测试前写入 App 包。新的 `POST /v1/...` 课文如果要被 UI 测试读到，就要在这个步骤里写成对应的 `名称.json`，并让 `App/PangyiApp.swift` 的 `CourseFixture` 能按路径读到。
6. 收藏项用现有 `StudyItem`：`russianText`、`chineseMeaning`、`reviewState.streak`。不要写 `sourceText`、`targetText`、`reviewCount`。去重音调用 `RussianTextProcessor.stripAcuteAccents(from:)`。翻译方向用 `Language`，调用 `translate(_:from:)`，结果取 `.translation`。没有 `TranslationDirection`。
7. 给 App 用的结构体必须写 `public init`。只标 `public` 的存储属性，成员构造方法仍是 internal。`StudyStatisticsSummary`、`WidgetSnapshot`、`LocalBackupSummary`、`LocalTeamGoal` 已补过。

## 你要独立做完的事

按这个顺序，做完一项再做下一项。每项都要有你自己跑过的证据。跑不了的写明原因，不要写成已验证。

1. 打开最新一次 `Pangyi iOS Build and Tests` 和 `Build Unsigned iOS IPA` 的日志。如果任务是 `cancelled` 且注解写着没有分到 hosted runner，就重新运行同一个工作流，直到真正开始编译。取消不等于通过。
2. 编译失败时，只根据日志里的 `error:` 改源码，推送到 `main`，再看新日志。不要同时大改无关文件。
3. `swift test` 和 `PangyiUITests` 都要通过。UI 测试目前依赖稳定标识 `feature.<id>` 和 `screen.<id>`。
4. 确认 `main` 上的 `Pangyi-iOS-IPA` 产物能下载。把产物页面的链接原样交给项目负责人。
5. 线上 Worker 还没有发布 E–N 的新路由。只靠安装包时，考试、资源和工具课文如果只从网络读取，手机会加载失败。你要么把这些 JSON 放进 App 包做离线回退，要么在项目负责人提供 Cloudflare 凭据之后，自己用现有 `backend/wrangler.toml` 部署到开发 Worker。没有凭据就不要要账号，直接做离线回退。
6. 真机测试由项目负责人操作。你要事先写出他只需执行的步骤：Sideloadly 覆盖安装、打开开发者模式、先看首页，再打开全部功能里每一个新入口。他回传截图或一句话现象后，你自己改，自己再打包。
7. 翻译在部分网络会直连超时。不要再改成自动重试。保留手动重试，并在「我的」里保留不发送原文的连接检查。

## 交付

你的回复只包含：改了哪些文件、哪次 GitHub Actions 运行号、安装包链接、还失败的测试原文。不要写方案代替代码。上下文不够就先提交已完成的修复，停在一个能编译的提交上，等项目负责人回复「继续」再做下一项。
