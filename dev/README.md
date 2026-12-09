# 本机联网开发 API

Node.js 24+。进程只监听 `127.0.0.1:9443`，无需云账户或 API 密钥。MyMemory 官方免费 GET 仅接收仓库翻译语料中的公开测试句，其他文本返回 422。俄语词典只接受预先列出的词条及常见词形，通过维基词典官方 REST 取第一义、可识别的重音及修订许可信息。释义为精简摘录，不复制例句。应用显示来源与 CC BY-SA 4.0 链接。歧义词显示候选，无上下文自动消歧。

每进程翻译和词典各最多 8 次上游调用，词形歧义涉及两次可能的词典请求。缓存只留在内存，命中不再次调用。上游 429 原样返回。这个小样本工具用于开发验证，停机清空缓存与计数。开放给更多终端前，应确认服务授权、隐私与跨进程限额。

## HTTPS 启动

```sh
mkdir -p .dev-tls
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=Pangyi-Dev-Root \
  -keyout .dev-tls/root.key -out .dev-tls/root.pem
openssl req -new -newkey rsa:2048 -nodes -subj /CN=localhost \
  -keyout .dev-tls/server.key -out .dev-tls/server.csr
printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\n' > .dev-tls/server.ext
openssl x509 -req -in .dev-tls/server.csr -CA .dev-tls/root.pem -CAkey .dev-tls/root.key \
  -CAcreateserial -days 1 -extfile .dev-tls/server.ext -out .dev-tls/server.pem
PANGYI_DEV_TLS_KEY=.dev-tls/server.key PANGYI_DEV_TLS_CERT=.dev-tls/server.pem node dev/server.mjs
```

如需命令行代理且已配置 `HTTPS_PROXY`，可用 `node --use-env-proxy dev/server.mjs`。密钥只存在被 Git 忽略的 `.dev-tls/` 中。验证 API：

```sh
curl --cacert .dev-tls/root.pem -H 'Content-Type: application/json' \
  -d '{"query":"книгами"}' https://127.0.0.1:9443/v1/lookup
```

在与本机服务同一台 Mac 上运行的开发模拟器中，将本次临时根证书添加到该模拟器：`xcrun simctl keychain booted add-root-cert .dev-tls/root.pem`。设置 Xcode build setting `PANGYI_API_BASE_URL=https://127.0.0.1:9443` 后重新编译，试用「书」「книгами」或语料中的公开句子。Xcode 项目默认无 URL，证书只用于开发模拟器。正常 HTTPS 证书校验始终开启。

[MyMemory API](https://mymemory.translated.net/doc/spec.php) · [MyMemory 免费额度](https://mymemory.translated.net/doc/usagelimits.php) · [MediaWiki REST](https://www.mediawiki.org/wiki/API:REST_API/Reference) · [词典数据许可](https://creativecommons.org/licenses/by-sa/4.0/)
