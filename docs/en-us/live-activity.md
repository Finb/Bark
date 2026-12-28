## Live Activity (Lock Screen / Dynamic Island)

This fork adds iOS **Live Activity** support on top of regular Bark notifications: the
`bark-server` fork starts / updates / ends Live Activities remotely through APNs
`liveactivity` pushes, and the app renders them with **ActivityKit** on the Lock Screen
and in the Dynamic Island (compact / minimal / expanded). Four built-in styles:

| style | What it shows |
| --- | --- |
| `progress` | title + subtitle + progress bar + percentage |
| `timer` | title + large monospaced timer (count up / count down / interval) |
| `text` | emoji + two lines of text (title / subtitle) |
| `countdown` | title + subtitle + auto-updating remaining time, shows "已结束" at zero |

> Local fork only — the App Store Bark app and `bark.ch3n4y.com` are untouched.

### Code map

| File | Purpose |
| --- | --- |
| `Common/LiveActivity/LiveActivityAttributes.swift` | `ActivityAttributes` definition: `style` + `ContentState` |
| `Common/LiveActivity/LiveActivityContent.swift` | `ContentState` (title/subtitle/progress/startAt/endAt/emoji), style enum, time/progress helpers, deep-link parsing |
| `Common/LiveActivity/LiveActivityManager.swift` | Observes and registers push-to-start / activity tokens, starts & ends activities locally, handles `bark://live/...` deep links |
| `Widget/LiveActivityWidget.swift` | `ActivityConfiguration`: Lock Screen card + the four Dynamic Island regions |
| `Widget/LiveActivityViews.swift` | SwiftUI views for all four styles (one layout branching on `style`) |
| `Widget/LiveActivityTheme.swift` | Accent color and corner radius |
| `Bark/Info.plist` | `NSSupportsLiveActivities` / `NSSupportsLiveActivitiesFrequentUpdates` |
| `Tools/LiveActivityCheck/main.swift` | Pure-logic self check (decoding, style fallback, timer mode, staleDate, deep-link parsing) |

### How it works

1. On first launch on an iOS 17.2+ device, the system issues a **push-to-start token**.
   `LiveActivityManager` observes `Activity<LiveActivityAttributes>.pushToStartTokenUpdates` and
   `POST {server}/register/live` with `push_to_start_token` + the device `device_key`
   (to every server in `ServerManager.shared.servers`).
2. `POST /live/start` sends an APNs `event=start` push to the push-to-start token; the system
   launches the Live Activity on the Lock Screen / Dynamic Island.
3. The app observes the activity's `pushTokenUpdates` and registers the **activity token** via
   `POST {server}/register/live` (`activity_token` + `activity_id`).
4. `POST /live/update` / `POST /live/end` send `event=update` / `event=end` to the activity token.
5. When the user dismisses the card or the activity ends, the app stops observing; the server
   deletes tokens that APNs reports as invalid.

### APNs configuration

| Setting | Where | Default | Notes |
| --- | --- | --- | --- |
| APNs Auth Key (`.p8`) | `apns/apns_certs.go`, const `apnsPrivateKey` in bark-server | Finb's Bark key | Replace with the PEM contents of your APNs Auth Key (Apple Developer → Keys) |
| Key ID | `apns/apns.go`, const `keyID` in bark-server | `LH4T9V5U4R` | The `<KEYID>` in `AuthKey_<KEYID>.p8` |
| Team ID | `apns/apns.go`, const `teamID` in bark-server | `5U8LBRXG3A` | Apple Developer → Membership details |
| Bundle ID | bark-server flag `--live-bundle-id` / env `BARK_LIVE_BUNDLE_ID` | `me.fin.bark` | Main app bundle ID; APNs topic = `<bundleID>.push-type.liveactivity` |
| Attributes type | bark-server flag `--live-attributes-type` / env `BARK_LIVE_ATTRIBUTES_TYPE` | `LiveActivityAttributes` | Must match `struct LiveActivityAttributes` in this app |

App-side requirements:

- The main app bundle ID (`PRODUCT_BUNDLE_IDENTIFIER`, `me.fin.bark` in this project) must match
  `--live-bundle-id`; the Widget extension bundle ID is `<bundleID>.Widget`.
- `Bark/Info.plist` declares `NSSupportsLiveActivities = true` and
  `NSSupportsLiveActivitiesFrequentUpdates = true`.
- The provisioning profile used for device builds must include Push Notifications (`aps-environment`).
- APNs headers are set by the server: `apns-push-type: liveactivity`,
  `apns-topic: <bundleID>.push-type.liveactivity`, `apns-priority: 10`, `apns-expiration: now+1h`.
- The server targets APNs production. Xcode Debug builds produce sandbox tokens that APNs rejects
  with `BadDeviceToken`; verify with a Release / TestFlight / App Store signed build (or switch the
  server to `HostDevelopment` temporarily).

### Server endpoints and examples

Provided by the bark-server fork — see `docs/LIVE_ACTIVITY.md` there for every field and error code.

| Method | Path | Description |
| --- | --- | --- |
| POST | `/register/live` | Register `push_to_start_token` and/or `activity_token` (called by the app) |
| POST | `/live/start` | Start a Live Activity (`style` required, push-to-start) |
| POST | `/live/update` | Update its content |
| POST | `/live/end` | End it (optional `dismissalDate`) |

```sh
# start
curl -X POST http://127.0.0.1:8080/live/start \
  -H 'Content-Type: application/json' \
  -d '{"device_key":"ynJ5Ft4atkMkWeo2PAvFhF","style":"progress","title":"Uploading","subtitle":"3 / 10","progress":0.3}'
# → {"code":200,"message":"success","timestamp":1766900000}

# update
curl -X POST http://127.0.0.1:8080/live/update \
  -H 'Content-Type: application/json' \
  -d '{"device_key":"ynJ5Ft4atkMkWeo2PAvFhF","title":"Uploading","subtitle":"7 / 10","progress":0.7}'

# end
curl -X POST http://127.0.0.1:8080/live/end \
  -H 'Content-Type: application/json' \
  -d '{"device_key":"ynJ5Ft4atkMkWeo2PAvFhF","title":"Done","subtitle":"10 / 10","progress":1}'
```

### Style fields

All timestamps are **Unix seconds**; `style` is fixed at `/live/start` and cannot be changed by `/live/update`.

| Field | Type | Notes |
| --- | --- | --- |
| `style` | string | `progress` / `timer` / `text` / `countdown`, required on start |
| `title` | string | Title, one bold line (15pt), truncated by the app |
| `subtitle` | string | Subtitle, one gray line (13pt), omitted when empty |
| `emoji` | string | Optional; shown for the `text` style |
| `progress` | number | `0`–`1` for `progress`, defaults to `0` (clamped, shown as `45%`) |
| `startAt` | integer | `timer`: with only `startAt` it counts up |
| `endAt` | integer | `timer`: with only `endAt` it counts down; with both it is an interval. Required for `countdown` |

- Stale state: `staleDate` = `endAt + 60s`, or 15 minutes after the last update when `endAt` is absent;
  the expired copy is "内容已过期".

### Local preview via deep link

```
bark://live/start?style=progress&title=Build&subtitle=CI&progress=0.45
bark://live/start?style=countdown&title=Noodles&endAt=1766900000
bark://live/start?style=timer&title=Run&startAt=1766900000
bark://live/start?style=text&emoji=🚀&title=Deploy&subtitle=v1.2.3
bark://live/end
```

### iOS 17.2+ limitations

- Live Activities need iOS 16.1+; remote start (APNs **push-to-start**) needs **iOS 17.2+**.
  On iOS 16.1–17.1 an activity can only be started in-app (deep link) and then updated / ended.
- The Dynamic Island is only shown on iPhone 14 Pro / Pro Max and later; other devices show the Lock Screen card only.
- A push-to-start token exists only after the device has opened this fork app at least once; otherwise
  `/live/start` returns `404 push-to-start token not found`.
- `/live/update` and `/live/end` need the activity token the app registers after the activity starts;
  calling them too early returns `404 activity not found`.
- If the user disables Live Activities for the app or dismisses the card, later update/end calls
  return `404 activity not found` (treat as ended, do not retry).
- Live Activities are read-only — no buttons. APNs delivery is best-effort and unordered.
- Frequent updates require `NSSupportsLiveActivitiesFrequentUpdates` (declared); keep updates ≥ 1s apart.
- The server keeps only the latest push-to-start token and up to 8 activity tokens per device; tokens
  rotate and the app re-registers them automatically.

### Local build & test

```sh
# CocoaPods (already installed in Pods/; run again if needed)
pod install

# Simulator build without signing
# NOTE: requires the iOS platform / simulator runtime installed
# (Xcode → Settings → Components). Without it xcodebuild reports
# "Unable to find a destination" / "iOS 26.2 is not installed" — use the
# swiftc static checks below in that case.
cd ~/code/Bark
xcodebuild -workspace Bark.xcworkspace -scheme Bark \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build

# Pure-logic self check for Live Activity models (verified on this machine)
swiftc Common/LiveActivity/LiveActivityContent.swift Tools/LiveActivityCheck/main.swift -o /tmp/live-activity-check
/tmp/live-activity-check   # → ALL CHECKS PASSED

# Type-check ActivityKit models + Widget views against the iOS simulator SDK
swiftc -typecheck -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  -target arm64-apple-ios17.2-simulator \
  Common/LiveActivity/LiveActivityContent.swift Common/LiveActivity/LiveActivityAttributes.swift \
  Widget/LiveActivityTheme.swift Widget/LiveActivityViews.swift Widget/LiveActivityWidget.swift

# Project tests
bundle exec fastlane tests
```

`LiveActivityManager.swift` references the app's `ServerManager`, so it is type-checked as part of
the Xcode app target build.

Always open `Bark.xcworkspace` (not `Bark.xcodeproj`). Remove temporary artifacts after testing.
