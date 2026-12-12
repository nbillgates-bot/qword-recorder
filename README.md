# QWORD 发货录像

电商卖家用的发货 / 退货录像举证工具。扫描快递面单自动开录，视频按单号归档，
用于售后纠纷时调取证据。iOS / Android / 桌面同一套代码。

## 目录结构

```
recorder/
├── apps/
│   └── recorder_app/          # Flutter App，同时构建 iOS / Android / macOS / Windows / Web
├── packages/
│   ├── rec_core/              # 纯 Dart：实体、仓库接口、用例、单号与水印规则
│   ├── rec_data/              # drift + SQLite 持久化
│   ├── rec_ui/                # QWORD 品牌设计系统与通用组件
│   └── rec_recorder/          # 录制能力抽象，含 Android CameraX / iOS AVFoundation 实现
├── docs/
│   ├── ENGINEERING_RULES.md   # 开发规范（分层、复用、命名、同步字段）
│   ├── COMPONENTS.md          # 组件与函数登记表
│   ├── SETUP.md               # 本机环境搭建
│   └── RELEASE.md             # 构建、签名与 TestFlight 发布
├── .github/workflows/         # iOS 云端构建
└── codemagic.yaml             # 备用的 Codemagic 配置（当前未使用）
```

## 快速开始

```bash
flutter pub get
dart analyze apps/recorder_app packages/rec_core packages/rec_data packages/rec_ui packages/rec_recorder
(cd apps/recorder_app && flutter test)
(cd apps/recorder_app && flutter run)   # 需要连接的设备或模拟器
```

环境配置见 [docs/SETUP.md](docs/SETUP.md)，发布流程见 [docs/RELEASE.md](docs/RELEASE.md)。

## 当前状态

| 模块 | 状态 |
|---|---|
| 首页 / 录制 / 证据库 / 设置 四个页面 | 完成，手机与桌面自适应 |
| SQLite 持久化（drift） | 完成，录像元数据、设置、设备 ID |
| 扫码识别（ZXing / Vision） | 逻辑完成，有单元测试 |
| 相机预览、录制、水印烧录 | 代码完成，**真机效果待验证**（iOS 已修预览纹理未刷新、录制中不识别两个致命 bug） |
| 进页面自动开录 → 识别单号补水印 → 换单自动切段 | 完成，Dart 侧有 5 个流程测试 |
| 自动对焦 / 自动变焦 | 判定逻辑有测试，真机效果待验证 |
| iOS 云端构建 → TestFlight | 打通，可在 iPhone 上安装 |
| macOS / Windows 原生录制 | 未做，点首页按钮进入录制页只有黑块，录像零功能 |
| 视频播放 | 未做，点列表暂无反应 |
| 真实存储统计 | 未做，首页数字是演示值 |
| 证据包导出 | 未做 |
| 局域网备份 / 网盘备份 | 未做，设置里标"即将推出" |

测试规模：rec_core 13 个、rec_data 7 个、app 6 个、iOS 录制逻辑 9 个、Android 条码解码 6 个。

## 已知限制

- 开发机是 2015 款 Intel iMac（macOS 12），只能用 Flutter 3.35.7 和 Xcode 14.2，
  **无法为 iOS 17+ 真机出包**，iOS 发布全部依赖 GitHub Actions。
- Android 模拟器在该机器上跑相机预览会因软件渲染过载崩溃。
- 演示数据只在首次启动时写入，正式发版前需去掉 `main.dart` 里的播种逻辑。
- `Info.plist` 的显示名仍是 "Recorder App"，上架前需改成品牌名。

## 品牌

- 品牌色取自官网 [www.qword.com](https://www.qword.com)：主色 `#FF5A1F`，
  按下态 `#EA4A0E`，浅底 `#FFF5F0`；圆角 8 / 12 / 18 / 26。
- 设计 token 集中在 `packages/rec_ui/lib/src/tokens/`。
