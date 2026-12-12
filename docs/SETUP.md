# 开发环境搭建

记录本项目在本机上的完整工具链配置。换机器或重装系统时照此重建。

## 机器限制（最重要的一条）

本机是 **2015 款 iMac（iMac17,1，Intel）**，系统最高只能到 **macOS 12.7.6**。

由此推出两条硬限制：

| 限制 | 后果 |
|---|---|
| 新版 Flutter 自带的 Dart 要求 macOS 14+ | 只能用 **Flutter 3.35.7 / Dart 3.9.2** |
| Xcode 26 要求 macOS 15.6+ | 本机最高只能装 **Xcode 14.2**，仅支持到 iOS 16.2 |

所以：

- **本机能做**：Android 开发与模拟器、iOS 模拟器（iOS 16.2）、代码编写与单元测试
- **本机不能做**：为 iOS 17+ 真机出包、向 App Store 上传。这两件事交给 GitHub Actions（见 [RELEASE.md](RELEASE.md)）

## 工具链版本与路径

| 工具 | 版本 | 位置 |
|---|---|---|
| Flutter | 3.35.7（Dart 3.9.2） | `~/development/flutter` |
| JDK | Temurin 17.0.21.1 | `~/development/jdk17/jdk-17.0.21.1+2/Contents/Home` |
| CocoaPods | 1.12.1 | `~/.gem/ruby/2.6.0/bin` |
| Xcode（本机） | 14.2 / Build 14C18 | `/Applications/Xcode.app` |
| Android SDK | platform 36、build-tools 36.0.0、NDK 27.0.12077973、CMake 3.22.1 | `~/development/android-sdk` |

环境变量写在 `~/.zshrc` 的 `# recorder-dev-env` 段：

```zsh
export JAVA_HOME="$HOME/development/jdk17/jdk-17.0.21.1+2/Contents/Home"
export GEM_HOME="$HOME/.gem/ruby/2.6.0"
export GEM_PATH="$HOME/.gem/ruby/2.6.0"
export PATH="$HOME/development/flutter/bin:$JAVA_HOME/bin:$HOME/.gem/ruby/2.6.0/bin:$PATH"
export ANDROID_HOME="$HOME/development/android-sdk"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
export FLUTTER_STORAGE_BASE_URL="https://storage.flutter-io.cn"
export PUB_HOSTED_URL="https://pub.flutter-io.cn"
```

`~/.ssh/config` 里有 GitHub 走 443 端口的配置（本机 22 端口不通）：

```
Host github.com
  HostName ssh.github.com
  Port 443
  User git
```

## 国内网络配置

这台机器访问 Google / Gradle 官方源经常超时，已改用镜像：

**Gradle 发行版**：`apps/recorder_app/android/gradle/wrapper/gradle-wrapper.properties` 指向
`https://mirrors.cloud.tencent.com/gradle/gradle-8.12-all.zip`

**Maven 依赖**：`~/.gradle/init.gradle` 把仓库统一指向
`https://mirrors.cloud.tencent.com/nexus/repository/maven-public/`

```groovy
settingsEvaluated { settings ->
    settings.pluginManagement {
        repositories {
            maven { url 'https://mirrors.cloud.tencent.com/nexus/repository/maven-public/' }
            gradlePluginPortal()
        }
    }
    settings.dependencyResolutionManagement {
        repositories {
            maven { url 'https://mirrors.cloud.tencent.com/nexus/repository/maven-public/' }
        }
    }
}
```

注意：只在 settings 层配置，不要往 `allprojects` 里加仓库，否则会和 Flutter 工程的
`PREFER_SETTINGS` 模式冲突（报 "repository was added by settings file"）。

## 模拟器

**Android**：`recorder_pixel`（Android 14 / API 34 / google_apis / x86_64）

```bash
~/development/android-sdk/emulator/emulator -avd recorder_pixel \
  -no-snapshot-save -no-boot-anim -gpu swiftshader_indirect
```

已知问题：Intel Mac 上软件渲染 + 相机负载会让 QEMU 线程超时崩溃
（`detected a hanging thread 'QEMU2 main loop'`）。跑 UI 没问题，跑相机预览容易挂。

**iOS**：iPhone 14 / iOS 16.2

```bash
xcrun simctl boot "iPhone 14"
open -a Simulator
flutter build ios --simulator --debug
xcrun simctl install booted build/ios/iphonesimulator/Runner.app
xcrun simctl launch booted cn.recorder.recorderApp
```

模拟器没有真实相机，相机相关功能无法验证。

## 常用命令

```bash
# 依赖（monorepo 在根目录执行一次即可）
flutter pub get

# 静态检查
dart analyze apps/recorder_app packages/rec_core packages/rec_data packages/rec_ui packages/rec_recorder

# 测试
(cd packages/rec_core && dart test)
(cd packages/rec_data && flutter test)
(cd apps/recorder_app && flutter test)

# drift 代码生成（必须在包目录内执行，根目录会报 "Nothing to build"）
(cd packages/rec_data && dart run build_runner build --delete-conflicting-outputs)

# Android 打包
(cd apps/recorder_app && flutter build apk --debug)

# iOS 模拟器打包
(cd apps/recorder_app && flutter build ios --simulator --debug)
```

## 踩过的坑

| 现象 | 原因与解法 |
|---|---|
| `VM initialization failed: Current Mac OS X version 12.0 is lower than minimum supported version 14.0` | 新版 Flutter 不支持 macOS 12，改用 3.35.7 |
| `A snapshot build is required...` / Gradle 卡住 | `services.gradle.org` 不通，换腾讯镜像 |
| `repository 'maven' was added by settings file` | `init.gradle` 不能在 `allprojects` 里加仓库，只在 settings 层配置 |
| drift 生成 0 个文件 | `build_runner` 必须在包目录里跑，不能在 monorepo 根目录 |
| Android 模拟器进程消失 | Intel Mac 软件渲染过载，减少 `-cores`、加 `-memory`，或改用真机 |
| CocoaPods 装不上 | 系统 Ruby 2.6，需固定 `activesupport 6.1.7.10`、`zeitwerk 2.6.18`、`ffi 1.15.5`，并用 `SDKROOT` 指向 `MacOSX12.3.sdk` 编译 |
