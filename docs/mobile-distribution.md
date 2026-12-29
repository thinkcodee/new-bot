# NewBot 手机端分发与更新方案

设计提案，尚未发布。iPhone 通过 TestFlight 邀请测试，Android 从自有 HTTPS 服务器下载签名 APK。Mac 负责展示入口和配对。手机可以脱离 Mac 完成安装、检查和升级。实际构建和分发记录以[手机端交接表](mobile.md#交接表)为准。

## 用户会经历什么

| 场景 | iPhone | Android |
| --- | --- | --- |
| 首次安装 | 用相机扫 Mac 上的下载码，安装 Apple 的 TestFlight，回到邀请页，加入测试并安装 NewBot | 用相机扫下载码，在官网核对系统、架构、版本和大小，下载并打开 APK，按系统提示安装 |
| 第一次连 Mac | 在 NewBot 里打开「这台手机 → 连接电脑 → 扫描二维码」。用新的两分钟邀请配对，在 Mac 核对六码并选择授权 | 同左 |
| 日常更新 | TestFlight 通知或自动更新。也可在 TestFlight 中选 NewBot，点「更新」 | 在 NewBot 的「设置 → NewBot → 更新记录」查到新版，进入官网下载，打开 APK，在系统窗口点「更新」 |
| 更新后 | 正常原位升级重新打开原应用，沿用原有数据和配对。若授权已撤销，仍须重新配对 | 同左。签名冲突时保留旧版，先核对渠道 |

Mac 在「设备」左下保留单行「下载 App」入口。未配对时先展示下载页。选择手机系统后，只显示对应的下载码、简短安装提示和「已安装，去配对」。后续更新在手机上完成。配对页单独生成一次性邀请，邀请内容不经过下载站。

## 热更新的边界

| 改了什么 | 如何送达 | 生效时间 |
| --- | --- | --- |
| 邀请名额说明、下载地址、网页安装帮助 | 在自有服务器更新对应页面 | 下次打开或重新验证页面时 |
| App 内的更新说明、维护通知 | 如有需要，iOS 和 Android 共用只读的、版本化的纯文本清单，客户端只在内置位置展示 | 下次成功刷新后 |
| Flutter 页面、Dart 逻辑、原生插件、权限、存储迁移 | 从同一源码分别构建，iOS 发 TestFlight，Android 发新版签名 APK | 安装新构建、重新打开后 |
| Mac 能力变化 | Mac 独立发版，手机按现有协议和授权使用兼容能力 | 重新协商能力后 |

**首版只做内容刷新和整包更新。** Flutter 的 [Hot Reload](https://docs.flutter.dev/tools/hot-reload) 只用于调试。TestFlight 同样适用 [Apple 审核指南 2.2、2.5.2](https://developer.apple.com/app-store/review/guidelines/)，尤其要避免下载会引入或改变功能的代码。远端文本不能变成脚本、任意页面、深链、模型指令或权限开关。任何更新都不能自动扩大 Bot 范围或打开电脑执行。

如果确有大量紧急 Dart 修复，可以另行评估 [Shorebird](https://docs.shorebird.dev/code-push/faq/)。须先发布带对应运行时的基础包，再针对各平台、各基础版本分别构建和验证补丁。原生代码、原生插件变更和 Flutter 引擎升级仍需新包。引入前另审分发合规、补丁托管、故障回退和依赖成本。本期不接入。

## iPhone 通过 TestFlight 邀请

1. 确定长期维护的 Apple Developer 团队、App Store Connect 应用和 Bundle ID。当前 [Xcode 工程](../mobile/ios/Runner.xcodeproj/project.pbxproj) 使用开发标识。为 Runner 和 DecisionActivity 扩展分别配置分发签名，两者显示版本与构建号一致。使用正式归档，开发 IPA 和描述文件不对外分发。
2. 上传新构建并填写测试说明、反馈邮箱和审核信息。先建内部组验包，再建外部组。希望普通用户扫码参加时，采用**外部测试的公开邀请链接**。首个外测构建通过 Beta App Review 后开放，后续构建以 App Store Connect 的审核和分组可用状态为准。[Apple 外测流程](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/)
3. 在自有站点的 iOS 页提供「安装 TestFlight」和「加入测试」。前者打开 [Apple 的 TestFlight 下载页](https://apps.apple.com/app/testflight/id899247664)，后者使用 Apple 生成的真实邀请链接。网页不检测是否安装了 TestFlight。已安装者直接加入，未安装者获取后回到网页。公开链接可转发，若需限定名单，改用邮件邀请，页面只提示查看邀请邮件。
4. 每次发版把新构建分给相应测试组，在已加入的手机上确认可见。已加入者直接在 TestFlight 更新，或在其中为 NewBot 开启自动更新。手机「更新记录」提供指引，避免用统一版本清单推断每名测试者可见的构建。满员时停止拉新，已加入者仍可查看自己的可用构建。
5. 每个构建从上传起最多可测试 90 天。建议在剩 21 天和 7 天时提醒发布负责人检查替代构建。过期后旧版无法打开，恢复入口必须在 TestFlight 和网页上也能找到。此时请用户安装可用构建或等候新构建，不要求删除旧应用。[Apple 测试与更新说明](https://testflight.apple.com/)

## Android 从自有服务器分发

**首发先固定安装身份。** [Android 工程](../mobile/android/app/build.gradle.kts) 当前包名为 `com.nengyongbot.dev.new_bot_mobile`，最低 API 26，现有 CI 检查 ARM64。首期沿用已验证架构，下载页明确标注 Android 8.0 及以上、ARM64。选定长期包名与发行签名，保管并离线备份签名密钥，下载服务器只接收签好的产物。若调整包名，同步更新原生配置和[包检查](../mobile/tool/check_android.sh)。按目标地区和设备核对 [Android 开发者验证](https://developer.android.com/developer-verification)要求。

**老测试机单独验收。** 原位更新要求应用 ID 一致、签名相同或存在系统认可的轮换关系。本项目要求每次发布的 `versionCode` 严格递增。若老测试包的签名与发行签名不兼容，先保留老安装和数据，验证可行的迁移方式后再切换。不同包名是独立安装，不承诺继承配对、钥匙串或数据库。[Android 更新规则](https://developer.android.com/google/play/app-updates)及[版本号规则](https://developer.android.com/studio/publish/versioning)

### 最小服务器

一个自有 HTTPS 域名加静态文件即可。下面都是建议路径，不代表已有线上地址。

| 路径 | 用途 | 发布策略 |
| --- | --- | --- |
| `/m/ios/` | Mac 的 iPhone 下载码指向这里。维护 TestFlight 入口和邀请状态 | 短缓存，邀请换组无需更新 Mac |
| `/m/android/` | Android 下载码和 App 的「前往下载页」共用。页面展示当前可用版本、架构、大小、更新说明及安装帮助 | 短缓存，使用同一份已发布清单 |
| `/m/android/v1/latest.json` | Android 检查更新 | ETag 配合重新验证。允许明确暂停分发 |
| `/m/android/releases/26/NewBot-26-arm64.apk` | 版本化的签名安装包 | 不覆盖同名产物，支持断点续传。暂停分发时关闭有问题的下载并清缓存 |
| `/m/v1/notices.json` | 可选，两端共享的更新说明或维护通知 | 只读文本，失败时回到内置说明 |

Android 清单示例。数字仅供演示，发布任务从最终签名包提取真实值。

```json
{
  "schema": 1,
  "channel": "android-direct",
  "available": true,
  "versionName": "0.1.0",
  "versionCode": 26,
  "minSdk": 26,
  "abi": "arm64-v8a",
  "bytes": 24800000,
  "notes": {
    "zh-Hans": "改善断线后的重连体验",
    "en": "Improved reconnection after network interruptions."
  }
}
```

1. **检查。** 手机复用[更新记录](../mobile/lib/settings/settings_page.dart)。Android 在用户点「检查更新」时请求清单，也可在回到前台时每天最多自动查一次，只提示，不阻塞启动。复用 [PhonePlatform](../mobile/lib/runtime/phone_platform.dart) 的原生通道，另取数值构建号、系统版本和架构。当前 `version()` 只负责显示。用本机数值与同一渠道的 `versionCode` 比较，不能按显示字符串排序。
2. **校验。** 仅请求内置 HTTPS 源站，拒绝跨域跳转。限定响应体大小、超时、字段类型、取值、文案长度和支持的 schema。检查渠道、可用状态、系统、架构后再比较版本。数值更高才提示更新。较低版本不降级，暂停发布、离线、超时或清单异常分别提示，不能误报「已是最新」。不上传 Bot、聊天、配对凭据、设备名或稳定设备标识。
3. **交给系统。** 用户选择「前往下载页」后只打开固定官网下载地址。官网根据已校验的正整数构建号生成同源 APK 路径。首次若提示安装来源，用户核对来源后按系统提示授权本次使用的浏览器。由系统确认安装，NewBot 不申请安装其他应用的权限。更新是否完成以重启后原生读到的新构建号为准。[Android 官网分发说明](https://developer.android.com/distribute/marketing-tools/alternative-distribution)
4. **可选内容热更新。** 公告清单只接收 `schema`、`revision`、生效和过期时间、目标平台、目标构建范围与中英文纯文本。客户端只展示未过期且适用的内容，按平台分别匹配。以修订号去重，缓存最近一份有效结果，过期即隐藏。撤回时发更高修订号的空列表。无需公告时可以省去这个端点。

## 发布顺序和故障恢复

- **公共检查**　保留[现有 CI](../.github/workflows/mobile.yml)的格式、分析、测试及包检查。新增独立的手机发行任务，记录源码提交、平台构建号、兼容协议和数据迁移结果。签名及发布只在授权的发行环境执行，与桌面 `v版本号` 的流程隔离。
- **iOS**　[检查主程序与扩展](../mobile/tool/check_release.sh)，归档后经内部组、外部组分批放量。故障时停止有问题的测试构建，提供更高构建号的修复版。确认旧数据库能迁移，不能只依赖切回旧包。
- **Android**　先跑包内容检查，再用 [apksigner](https://developer.android.com/tools/apksigner) 的 `verify --verbose --print-certs` 验证最终 APK，核对预期签名证书、包名、构建号和 ABI。上传后从实际下载路径回读并比对产物摘要，真机覆盖安装通过后再原子切换清单。故障时设为不可用并撤下异常包，已升级用户等更高构建号的修复包。
- **Mac 兼容**　当前[手机请求](../mobile/lib/pairing/protocol.dart)提供协议 7 至 1，[握手结构](../shared/mobile.ts)未提供手机应用版本与分发渠道。Mac 不凭设备名判定更新。涉及协议时先交付兼容的 Mac，再分别推送手机包。只限制不兼容的操作，其他电脑和手机本地功能照常使用。详见[独立更新](mobile.md#独立更新)。

## 上线前验收

- iPhone 新用户未装和已装 TestFlight 两条路径，验证外测邀请、满员、过期、手动更新和自动更新。至少在一个真实外测账号上确认新构建可见。
- Android 核对首装、拒绝安装来源、下载中断后重试、同签名覆盖、签名不符、错误架构、版本相同、较旧清单、服务暂停和网络失败。安装中取消应能继续使用旧版。
- 两端从上一个真实发行构建原位升级，核对本地数据库、草稿、模型设置、配对、局域网和 Tailscale 独立授权、未完成任务收据。升级后不能新增权限或重复委托任务。
- 核对两个下载码可长期使用且不会发起配对。断开下载站后已装手机仍能配对和使用。手机端与旧 Mac、新 Mac 分别测试。公开前替换演示值，确认下载页、隐私说明、反馈入口和关闭分发的流程。
