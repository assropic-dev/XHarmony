# XHarmony

XHarmony 是面向 HarmonyOS 的独立客户端项目，由 ArkTS、ArkUI 和 HDS 构建。应用首次打开时可选择**体验演示**。示例账号与帖子用于演示。

## 功能

- **演示模式**使用示例数据展示首页、探索、通知、书签、个人页和私信。演示中的发帖、点赞、关注和私信操作只更新当前应用会话。示例媒体会从资源地址加载。
- **X 授权**通过系统浏览器使用 OAuth 2.0 PKCE，只读取已授权账号的资料和倒序关注时间线。需要自行登记 X 开发者应用和 HTTPS 回调。X API 权限、配额和额度由所用开发者账户提供。具体设置见 [OAuth 回调部署](web/oauth/README.md)。
- **应用内代理**使用嵌入的 Mihomo 内核，支持用户自行导入订阅或添加节点。代理默认关闭。代理配置和应用设置保存在当前设备上。OAuth 令牌通过 HarmonyOS AssetStore 存储。

网页链接由系统浏览器打开。实时推荐、搜索、通知、私信、发帖和翻译暂未接入官方 API。

## 构建

本项目在 macOS arm64 上验证，构建使用 DevEco Studio 的 HarmonyOS SDK **26.0.1**，配置的最低兼容 SDK 为 **26.0.0**。需要 Go **1.27.1**、`ohpm` 和 `hvigorw`。单元测试使用 Node.js 26 和 TypeScript 编译器。

把源码放在纯 ASCII 路径下。若 DevEco Studio 安装在 macOS 默认位置，可从项目根目录直接运行。

```sh
./scripts/build.sh
```

使用自定义安装目录时，将 `DEVECO_SDK_HOME` 设为包含 `default/openharmony/native` 的 SDK 根目录，并将对应的 `ohpm` 和 `hvigorw` 加入 `PATH`。

构建脚本先从 `native_mihomo/` 交叉编译 `arm64-v8a` 的 `libxproxycore.so`，再安装 OHPM 依赖并打包。生成的未签名 HAP 位于 `entry/build/default/outputs/default/entry-default-unsigned.hap`。首次构建需要下载 Go 模块。设备安装请在 DevEco Studio 中配置自己的开发签名。公开版包名为 `com.xharmony.opensource`。

## 测试

测试可以使用 DevEco Studio 自带的 TypeScript。将以下路径改为实际安装位置。

```sh
export DEVECO_HOME="/Applications/DevEco-Studio.app/Contents"
node --test tests/oauth-native.test.cjs web/oauth/callback.test.cjs
```

测试覆盖 PKCE、令牌存储、模拟 API 请求和静态回调页。真实账号和真机验收需要可用的 X 开发者应用、回调站点和已签名 HAP。

## 许可证

本仓库源码采用 [GPL-3.0-only](LICENSE)。应用内代理使用 [Mihomo v1.19.15](https://github.com/MetaCubeX/mihomo/tree/v1.19.15)，该固定版本的 [上游许可证](https://github.com/MetaCubeX/mihomo/blob/v1.19.15/LICENSE) 为 GPLv3。`native_mihomo/go.mod` 和 `go.sum` 记录构建所用模块的版本与校验值。分发 `.so` 或 HAP 时，应按适用许可提供许可证、第三方声明及对应源码和构建脚本。

使用 X API 前，请确认你的应用用途符合 [X 开发者协议](https://docs.x.com/developer-terms/agreement) 和 [X 开发者政策](https://docs.x.com/developer-terms/policy)。

项目沿用原版 X 标识。X 标识的权利归 X Corp。 [X 品牌指南](https://about.x.com/en/who-we-are/brand-toolkit)
