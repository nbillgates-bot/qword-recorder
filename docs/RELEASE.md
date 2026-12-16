# 构建与发布

iOS 包在 **GitHub Actions** 上构建并自动上传 TestFlight。本机 Xcode 14.2 无法为
iOS 17+ 出包，原因见 [SETUP.md](SETUP.md)。

## 关键标识

| 项 | 值 |
|---|---|
| 代码仓库 | `git@github.com:nbillgates-bot/qword-recorder.git` |
| Bundle ID | `cn.recorder.recorderApp`（大小写敏感） |
| Team ID | `RCU8S2RDG8`（Wuyi Yufeng Network Technology Co., Ltd.） |
| App Store Connect Apple ID | `6845500215` |
| App Store Connect API Key ID | `6DQWR343SK` |
| 描述文件名 | `QWORD AppStore`（App Store 分发类型） |
| 分发证书 | `Apple Distribution: Wuyi Yufeng Network Technology Co., Ltd. (RCU8S2RDG8)` |
| 工作流文件 | `.github/workflows/ios-testflight.yml` |

## 需要的 Secrets

仓库 Settings → Secrets and variables → Actions：

| Name | 内容 | 存放位置 |
|---|---|---|
| `APPSTORE_ISSUER_ID` | API Key 的 Issuer ID（UUID） | App Store Connect → 用户和访问 → 集成 |
| `APPSTORE_KEY_ID` | `6DQWR343SK` | 同上 |
| `APPSTORE_PRIVATE_KEY` | `AuthKey_6DQWR343SK.p8` 全文 | 仅生成时下载一次 |
| `CERT_P12_BASE64` | 分发证书 `.p12` 的 base64 | 钥匙串导出 |
| `CERT_PASSWORD` | 导出 `.p12` 时设的密码 | 自行保管 |
| `PROFILE_BASE64` | `QWORD_AppStore.mobileprovision` 的 base64 | 开发者后台下载 |
| `DEVELOPMENT_TEAM` | `RCU8S2RDG8` | developer.apple.com → Membership |

base64 转换（macOS 用 `-i`，粘贴用 `pbcopy`）：

```bash
base64 -i 证书.p12 | pbcopy
base64 -i QWORD_AppStore.mobileprovision | pbcopy
```

## 构建流程

触发：仓库 Actions → `iOS 构建并上传 TestFlight` → Run workflow → `main`
（也可由 `main` 分支上 `apps/`、`packages/` 的改动自动触发）

步骤与含义：

| 步骤 | 说明 |
|---|---|
| 切换到 Xcode 26 | 镜像默认是 16.4，不切会导致上传被 Apple 拒绝 |
| 获取依赖 / 静态检查 / 单元测试 | 任一失败即终止，避免带病发布 |
| 写入 API 密钥 | 把 `.p8` 放到 `~/.appstoreconnect/private_keys/` |
| 安装证书与描述文件 | 导入临时钥匙串，装进 `~/Library/MobileDevice/Provisioning Profiles/` |
| 安装 Pods | `pod install` |
| 编译（不签名） | `flutter build ios --release --no-codesign` |
| 打包并签名 | `xcodebuild archive`，手动签名 |
| 导出 IPA | `xcodebuild -exportArchive` |
| 上传 TestFlight | `xcrun altool --upload-app` |

产物同时上传为 Actions artifact，保留 14 天。

## 为什么用手动签名

Xcode 的自动签名在 CI 上 archive 时会索要**开发**描述文件，而开发描述文件要求
账号下至少注册一台设备，于是报：

```
Your team has no devices from which to generate a provisioning profile
No profiles for 'cn.recorder.recorderApp' were found
```

试过三次自动签名都不行（删写死的 `CODE_SIGN_IDENTITY`、改 `Apple Distribution`、
改回覆盖设置），最终改为手动签名：CI 预装 App Store 分发证书和描述文件，
分发描述文件不要求注册设备。

相关配置：

- `apps/recorder_app/ios/export_options.plist` —— `signingStyle=manual`，
  `provisioningProfiles` 里把 Bundle ID 映射到描述文件名
- `apps/recorder_app/ios/Podfile` —— 对 Pods 目标设 `CODE_SIGNING_ALLOWED=NO`，
  否则 sqlite3 等库会报 "does not support provisioning profiles"

## 签名相关的踩坑记录

| 报错 | 原因 | 解法 |
|---|---|---|
| `Your team has no devices` | 自动签名要开发描述文件 | 改手动签名 |
| `conflicting provisioning settings` | `CODE_SIGN_STYLE=Automatic` 与手动 `CODE_SIGN_IDENTITY` 互斥 | 不能混用，二选一 |
| `Pods-Runner does not support provisioning profiles` | 描述文件被传播到 Pods 子目标 | Podfile 里 `CODE_SIGNING_ALLOWED=NO` |
| `exportArchive requires a provisioning profile` | `export_options.plist` 缺 `provisioningProfiles` 映射 | 补全映射和证书名 |

## 发布到手机测试

1. App Store Connect → 我的 App → QWORD发货录像 → **TestFlight**
2. 等构建版本处理完成（10–30 分钟）；若显示"缺少合规性"，点进去选"没有使用加密"
3. **内部测试员** → `+` → 添加自己的 Apple ID
4. 手机 App Store 安装 **TestFlight**，打开后接受邀请并安装 App

## 成本

仓库已设为 **public**，公开仓库的 GitHub Actions（含 macOS runner）免费，不再受私有仓库
2,000 分钟/月（macOS 按 10 倍计费）的限制。之前额度用完导致任务未启动，切 public 后恢复。

## 已知限制

- 本机无法出 iOS 包，所有 iOS 发布走云端
- 订阅权益以 App Store 交易为准（StoreKit 2，`currentEntitlements` + `Transaction.updates`），
  但没有服务端收据校验：越狱设备伪造本地回执仍可能骗过判断，需要服务端时再补
- 隐私政策 / 用户协议在 App 内（`/privacy`、`/terms`），App Store Connect 的
  「隐私政策网址」仍需填一个公网地址，否则提交审核会被拦
- 上传要求 Xcode 26 / iOS 26 SDK（Apple 2026 年 4 月起的规定）
- 首次构建若报 `altool` 相关错误，可改用 `xcrun notarytool` 或 Transporter
