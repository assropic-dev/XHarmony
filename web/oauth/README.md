# XHarmony 的 X 登录回调

`callback.html` 是系统浏览器与鸿蒙应用之间的 HTTPS 回调页。X 返回授权结果后，页面清除地址栏中的查询参数，尝试唤起 XHarmony，并提供“返回 XHarmony”按钮。代码交换和时间线请求在手机上执行。

## 登记 X 开发者应用

在 X Developer Console 中创建或选择 XHarmony 的应用，打开用户认证设置。按实际用途填写应用及站点信息。[X Developer Console](https://console.x.com/) · [X 官方应用配置说明](https://docs.x.com/fundamentals/developer-apps)

| 控制台项目 | XHarmony 的配置 |
| --- | --- |
| 应用名称 | XHarmony。若控制台要求唯一名称，使用能辨认本应用的名称。 |
| 用途说明 | 在鸿蒙原生客户端中，由用户在 X 授权登录后读取该账号资料和按时间倒序排列的关注时间线。 |
| Type of App | `Native App`（公共客户端），启用 OAuth 2.0。 |
| App permissions | 如控制台显示此项，选择 `Read`。 |
| Website URL | `https://example.com/xharmony/` |
| Callback URI / Redirect URL | `https://example.com/xharmony/oauth/callback` |
| Client ID | 从应用的 Keys and Tokens 区域取得公开的 OAuth 2.0 Client ID，配置到 XHarmony。 |

手机使用系统浏览器发起授权，生成随机 `state` 及 PKCE `code_verifier`，采用 `S256`。本次 scope 为 `tweet.read users.read offline.access`。前两项用于读取账号和主页时间线，最后一项用于刷新授权。公共客户端以 Client ID 和 PKCE 完成代码交换，手机及回调页面均无需 Client Secret。[X OAuth 2.0 与 PKCE](https://docs.x.com/fundamentals/authentication/oauth-2-0/authorization-code) · [时间线接口及所需 scope](https://docs.x.com/x-api/users/get-timeline)

## 部署应用介绍与回调

用你自己的 HTTPS 域名替换 `example.com`，按以下路径提供静态文件，并把最终的 HTTPS 回调地址填写到 XHarmony 的授权设置中。

| HTTPS 路径 | 工程文件 |
| --- | --- |
| `/xharmony/` | `web/index.html`，公开应用介绍 |
| `/xharmony/oauth/callback` | `web/oauth/callback.html`，OAuth 回调 |

两个页面均直接返回 `200` 和 `text/html; charset=utf-8`。核对授权请求、控制台与令牌交换中的 `redirect_uri` 完全一致，包括路径大小写和末尾斜杠。

静态服务器和 CDN 会先收到包含 OAuth 参数的请求，再由浏览器执行地址栏清理。为这条路由关闭请求日志或只记录路径，检查代理和 CDN 的错误日志也不会保存完整查询。为响应设置 `Cache-Control: no-store` 和 `Referrer-Policy: no-referrer`，按原文件提供 HTML，关闭该路由的统计、回放和脚本注入。页面中的 CSP 哈希与内嵌脚本、样式的字节对应。

使用 Nginx 时，将下面两个精确 `location` 加入你自己的 HTTPS 站点，将 `alias` 改为服务器上文件的绝对路径。

```nginx
location = /xharmony/ {
    alias /srv/XHarmony/web/index.html;
    default_type text/html;
    charset utf-8;
    add_header Referrer-Policy "no-referrer" always;
    add_header X-Content-Type-Options "nosniff" always;
}

location = /xharmony/oauth/callback {
    alias /srv/XHarmony/web/oauth/callback.html;
    default_type text/html;
    charset utf-8;
    access_log off;
    add_header Cache-Control "no-store" always;
    add_header Referrer-Policy "no-referrer" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-Frame-Options "DENY" always;
}
```

## 手机接收结果

应用使用固定 URI `com.xharmony.opensource://oauth/callback` 接收返回。成功时附带唯一的 `code`、`state`。取消或失败时附带唯一的 `error`、`state`。回调页只转交这些字段。应用核对协议、主机、路径、当前待处理请求和随机 state，使用对应 verifier 将一次性授权码与最初登记的 HTTPS redirect_uri 提交给 X。X 的文档给出 30 秒的授权码有效时间，请及时返回应用完成交换。[X 授权码与令牌说明](https://docs.x.com/fundamentals/authentication/oauth-2-0/authorization-code)

时间线的正式验收需要应用在开发者账户中具备相应 API 访问权、可用额度与请求配额。授权后先读 `GET /2/users/me`，再用返回的用户 ID 调用 `GET /2/users/{id}/timelines/reverse_chronological`。分别记录首次读取和手动刷新的状态与条数。公开 Client ID、用户授权完成和真实 API 返回帖子是三个独立检查点。[当前账号](https://docs.x.com/x-api/users/get-my-user) · [倒序主页时间线](https://docs.x.com/x-api/users/get-timeline) · [X API 额度](https://docs.x.com/x-api/getting-started/pricing)

## 本地回调检查

从项目根目录运行 `node --test web/oauth/callback.test.cjs`，使用模拟授权结果检验地址清理、返回参数、取消和异常输入。站点上线后，分别用无参数请求检查上述两个 HTTPS 地址的页面与响应头，再从手机发起一次 X 授权。
