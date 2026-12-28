## Live Activity（锁屏实时活动 / 灵动岛）

本 fork 在 Bark 原有通知推送之外，新增了 iOS **Live Activity** 支持：服务端（`bark-server` fork）
通过 APNs `liveactivity` 推送远程启动 / 更新 / 结束实时活动，App 端用 **ActivityKit** 实现
锁屏卡片与灵动岛（compact / minimal / expanded）展示，内置 4 种样式：

| style | 展示形态 |
| --- | --- |
| `progress` | 标题 + 副标题 + 进度条 + 百分比 |
| `timer` | 标题 + 大号等宽计时器（正计时 / 倒计时 / 区间计时） |
| `text` | emoji + 两行文字（title / subtitle） |
| `countdown` | 标题 + 副标题 + 自动倒数的剩余时间，到 0 显示「已结束」 |

> 仅作用于本地 fork，不会改动线上 App Store 版 Bark 与 `bark.ch3n4y.com`。

### 代码位置

| 文件 | 作用 |
| --- | --- |
| `Common/LiveActivity/LiveActivityAttributes.swift` | `ActivityAttributes` 定义：`style` + `ContentState` |
| `Common/LiveActivity/LiveActivityContent.swift` | `ContentState`（title/subtitle/progress/startAt/endAt/emoji）、样式枚举、时间/进度计算、深链参数解析 |
| `Common/LiveActivity/LiveActivityManager.swift` | 监听并上报 push-to-start token 与 activity token、本地启动/结束活动、处理 `bark://live/...` 深链 |
| `Widget/LiveActivityWidget.swift` | `ActivityConfiguration`：锁屏卡片 + 灵动岛四区域 |
| `Widget/LiveActivityViews.swift` | 4 种样式的 SwiftUI 视图（一套布局按 `style` 分支） |
| `Widget/LiveActivityTheme.swift` | 主色与圆角 |
| `Bark/Info.plist` | `NSSupportsLiveActivities` / `NSSupportsLiveActivitiesFrequentUpdates` |
| `Tools/LiveActivityCheck/main.swift` | 纯逻辑静态检查（解码、样式兜底、计时模式、staleDate、深链解析） |

### 工作流程

1. iOS 17.2+ 真机首次打开 App 后，系统产生 **push-to-start token**；`LiveActivityManager` 监听
   `Activity<LiveActivityAttributes>.pushToStartTokenUpdates`，自动 `POST {server}/register/live`
   上报（`push_to_start_token` + 设备 `device_key`，对 `ServerManager.shared.servers` 里的每个服务器都报）。
2. 服务端 `POST /live/start` 用 push-to-start token 发 APNs `event=start` 推送，系统在锁屏 / 灵动岛拉起活动。
3. App 收到活动后，监听该 Activity 的 `pushTokenUpdates`，把 **activity token** 上报到
   `POST {server}/register/live`（`activity_token` + `activity_id`）。
4. 服务端 `POST /live/update` / `POST /live/end` 用 activity token 发 `event=update` / `event=end`。
5. 用户划掉卡片或活动结束后，App 停止监听；服务端收到 APNs 无效 token 响应时自动删除 token。

### APNs 配置

Live Activity 推送依赖自己的 APNs 凭据，需要准备并在服务端配置：

| 配置项 | 位置 | 默认值 | 说明 |
| --- | --- | --- | --- |
| APNs Auth Key (`.p8`) | `bark-server` 的 `apns/apns_certs.go` 中 `apnsPrivateKey` 常量 | Finb 的 Bark 私钥 | 换成你在 Apple Developer → Keys 创建的 APNs Auth Key 的 PEM 文本 |
| Key ID | `bark-server` 的 `apns/apns.go` 中 `keyID` 常量 | `LH4T9V5U4R` | `AuthKey_<KEYID>.p8` 文件名里的 Key ID |
| Team ID | `bark-server` 的 `apns/apns.go` 中 `teamID` 常量 | `5U8LBRXG3A` | Apple Developer → Membership details 里的 Team ID |
| Bundle ID | `bark-server` 启动参数 `--live-bundle-id` / 环境变量 `BARK_LIVE_BUNDLE_ID` | `me.fin.bark` | 主 App 的 Bundle ID；APNs topic = `<bundleID>.push-type.liveactivity` |
| Attributes 类型名 | `bark-server` 启动参数 `--live-attributes-type` / 环境变量 `BARK_LIVE_ATTRIBUTES_TYPE` | `LiveActivityAttributes` | 必须与本 App 的 `struct LiveActivityAttributes` 同名 |

App 端要求：

- 主 App Bundle ID（`PRODUCT_BUNDLE_IDENTIFIER`，当前工程为 `me.fin.bark`）必须与
  `--live-bundle-id` 一致；Widget 扩展的 Bundle ID 为 `<bundleID>.Widget`。
- `Bark/Info.plist` 已声明 `NSSupportsLiveActivities = true` 与
  `NSSupportsLiveActivitiesFrequentUpdates = true`。
- 真机签名用的 Provisioning Profile 需包含 Push Notifications 能力（`aps-environment` entitlement）。
- APNs 推送头由服务端自动设置：`apns-push-type: liveactivity`、
  `apns-topic: <bundleID>.push-type.liveactivity`、`apns-priority: 10`、`apns-expiration: now+1h`。
- 服务端固定使用 APNs 生产环境；Xcode Debug 安装的包拿到的是 sandbox token，会返回
  `BadDeviceToken`，请用真机 Release / TestFlight / App Store 签名包验证（或在服务端临时切
  `HostDevelopment`）。

### 服务端接口与调用示例

接口由 `bark-server` fork 提供，详细字段与错误码见 bark-server 仓库的
`docs/LIVE_ACTIVITY.md`。概要：

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| POST | `/register/live` | 上报 `push_to_start_token` 和/或 `activity_token`（App 自动调用） |
| POST | `/live/start` | 启动 Live Activity（`style` 必填，push-to-start） |
| POST | `/live/update` | 更新内容 |
| POST | `/live/end` | 结束活动（可选 `dismissalDate`） |

`/live/start` 示例：

```sh
curl -X POST http://127.0.0.1:8080/live/start \
  -H 'Content-Type: application/json' \
  -d '{
    "device_key": "ynJ5Ft4atkMkWeo2PAvFhF",
    "style": "progress",
    "title": "文件上传中",
    "subtitle": "3 / 10 个文件",
    "progress": 0.3
  }'
```

响应：

```json
{ "code": 200, "message": "success", "timestamp": 1766900000 }
```

`/live/update` 示例：

```sh
curl -X POST http://127.0.0.1:8080/live/update \
  -H 'Content-Type: application/json' \
  -d '{ "device_key": "ynJ5Ft4atkMkWeo2PAvFhF", "title": "文件上传中", "subtitle": "7 / 10 个文件", "progress": 0.7 }'
```

`/live/end` 示例：

```sh
curl -X POST http://127.0.0.1:8080/live/end \
  -H 'Content-Type: application/json' \
  -d '{ "device_key": "ynJ5Ft4atkMkWeo2PAvFhF", "title": "上传完成", "subtitle": "10 / 10 个文件", "progress": 1 }'
```

`/register/live` 示例（App 端自动发送）：

```sh
curl -X POST http://127.0.0.1:8080/register/live \
  -H 'Content-Type: application/json' \
  -d '{ "device_key": "ynJ5Ft4atkMkWeo2PAvFhF", "push_to_start_token": "a1b2…" }'
```

### 4 种 style 字段说明

时间字段均为 **Unix 秒**；`style` 在 `/live/start` 时确定，`/live/update` 不能切换样式。

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `style` | string | `progress` / `timer` / `text` / `countdown`，`start` 必填 |
| `title` | string | 标题，一行加粗 15pt，过长由 App 截断 |
| `subtitle` | string | 副标题，一行灰色 13pt，缺省不占行 |
| `emoji` | string | 可选，`text` 样式显示在标题左侧（灵动岛 compact leading / minimal） |
| `progress` | number | `0`–`1`，`progress` 样式使用，缺省 `0`（App 端 clamp，显示为 `45%`） |
| `startAt` | integer | `timer`：只有 `startAt` 为正计时 |
| `endAt` | integer | `timer`：只有 `endAt` 为倒计时；两者都有为区间计时。`countdown` 必填 |

- `progress`：`title` / `subtitle` + 进度条；灵动岛 compact 显示环形进度与百分比。
- `timer`：`Text(timerInterval:)` 由系统自动刷新，锁屏 32pt 等宽数字。
- `text`：emoji + 两行文字。
- `countdown`：剩余时间 `03:20` / `1小时20分`，到 0 显示「已结束」，剩余 < 5 分钟换强调色。
- 过期态：`staleDate` = `endAt + 60s`（无 `endAt` 时为最近一次更新后 15 分钟），过期后文案「内容已过期」。

### App 内本地预览（深链）

不经过服务端也可以在 App 内直接启动活动，方便调试：

```
bark://live/start?style=progress&title=Build&subtitle=CI&progress=0.45
bark://live/start?style=countdown&title=泡面&endAt=1766900000
bark://live/start?style=timer&title=运动&startAt=1766900000
bark://live/start?style=text&emoji=🚀&title=发布完成&subtitle=v1.2.3
bark://live/end
```

### iOS 17.2+ 限制与已知限制

- Live Activity 需要 iOS 16.1+；服务端远程启动（APNs **push-to-start**）需要 **iOS 17.2+**。
  iOS 16.1–17.1 只能通过上面的 `bark://live/start` 深链在 App 内启动后，再接受 `update` / `end`。
- 灵动岛仅 iPhone 14 Pro / Pro Max 及之后机型显示；其他机型只显示锁屏卡片。
- push-to-start token 需要真机至少打开过一次本 fork App 并成功注册设备；未上报时 `/live/start`
  返回 `404 push-to-start token not found`。
- `/live/start` 后需要等 App 上报 `activity_token`，`/live/update` / `/live/end` 才能生效；
  活动未启动完成时会得到 `404 activity not found`。
- 用户在 设置 → Bark → 实时活动 关闭，或手动划掉卡片后活动结束，后续 update/end 返回
  `404 activity not found`（按正常结束处理，不重试）。
- Live Activity 不能放按钮，只做只读展示；APNs 推送尽力投递，不保证顺序。
- 高频更新需 `NSSupportsLiveActivitiesFrequentUpdates`（已声明），建议更新间隔 ≥ 1 秒。
- 服务端每设备只保留最新 1 个 push-to-start token、最多 8 个 activity token；token 会轮换，App 会自动重新上报。

### 本地 fork 的构建与测试

#### 环境

- Xcode（本机验证：Xcode 26.x，iOS Simulator SDK 26.2）
- CocoaPods（`Pods/` 已随工作区安装；重新安装执行 `pod install`）
- 始终打开 `Bark.xcworkspace`，不要用 `Bark.xcodeproj`

#### 构建（模拟器，免签名）

```sh
cd ~/code/Bark
xcodebuild -workspace Bark.xcworkspace -scheme Bark \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

> ⚠️ 需要先在 Xcode → Settings → Components 安装 iOS 平台 / 模拟器运行时（本机当前只装了
> iOS SDK，没有模拟器运行时，`xcodebuild` 会报 `Unable to find a destination` / `iOS 26.2 is not
> installed`）。没装运行时的情况下请用下面的 `swiftc` 静态检查，已在本机验证通过。

真机安装需要在 Xcode 里把主 App 与 Widget 扩展的 Team / Bundle ID 改成自己的签名配置。

#### 静态检查 / 逻辑单测（本机已验证）

`Tools/LiveActivityCheck/main.swift` 是针对 Live Activity 纯逻辑的断言脚本（不依赖 XCTest，
可在 macOS 上直接运行）：

```sh
cd ~/code/Bark
swiftc Common/LiveActivity/LiveActivityContent.swift Tools/LiveActivityCheck/main.swift -o /tmp/live-activity-check
/tmp/live-activity-check
# → ALL CHECKS PASSED
```

用 iOS 模拟器 SDK 对 Live Activity 模型 + Widget 视图做类型检查：

```sh
cd ~/code/Bark
swiftc -typecheck -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  -target arm64-apple-ios17.2-simulator \
  Common/LiveActivity/LiveActivityContent.swift Common/LiveActivity/LiveActivityAttributes.swift \
  Widget/LiveActivityTheme.swift Widget/LiveActivityViews.swift Widget/LiveActivityWidget.swift
# 无输出即通过
```

`LiveActivityManager.swift` 依赖 App 内的 `ServerManager`，随 App 目标一起参与 Xcode 构建/类型检查。

#### 工程自带测试

```sh
bundle exec fastlane tests
# 或
xcodebuild test -workspace Bark.xcworkspace -scheme Bark
```

测试完成后清理临时产物（例如 `/tmp/live-activity-check`），不要提交到仓库。
