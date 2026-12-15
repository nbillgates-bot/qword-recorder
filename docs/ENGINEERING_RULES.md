# 工程规范（必须遵守）

本文件是本项目所有开发者（含 AI 助手）的强制规范。写任何代码前先读本文件和 `docs/COMPONENTS.md`。

## 0. 三条铁律

1. **不写屎山**：分层、模块化、组件化；单一职责；依赖只能向内（UI → 应用 → 领域）。
2. **先复用，后新增**：新增功能前必须先查 `docs/COMPONENTS.md` 和现有代码。已有的直接用；相似的抽象成通用函数或组件后再用；确实没有才新建，并登记到 `docs/COMPONENTS.md`。
3. **手机与电脑同源**：同一套领域模型、数据层和业务逻辑跑在 iOS / Android / macOS / Windows 上；差异只允许出现在“平台实现层”和“自适应布局”里；所有数据结构从第一天起支持多设备同步。

## 1. 仓库结构（Monorepo，Dart pub workspace）

```
recorder/
├── apps/
│   └── recorder_app/        # 唯一的 Flutter App，同时构建 iOS/Android/macOS/Windows
├── packages/
│   ├── rec_core/            # 纯 Dart：实体、值对象、Repository 接口、用例、工具函数。不依赖 Flutter
│   ├── rec_ui/              # 设计系统：主题 tokens、通用组件、自适应布局。不含业务
│   ├── rec_data/            # 数据层：drift(SQLite)、Repository 实现、同步引擎
│   └── rec_recorder/        # 录制能力：Recorder 抽象接口 + 各平台原生实现（Pigeon）
├── server/                  # 后端（后续）：账号、会员、元数据同步、时间戳
└── docs/                    # 规范、架构、组件清单
```

依赖方向（只能单向）：

```
recorder_app → rec_ui, rec_data, rec_recorder → rec_core
rec_ui 不依赖 rec_data / rec_recorder
rec_core 不依赖任何其他包
```

## 2. App 内部分层（按功能切片）

```
lib/
├── app/                     # 启动、路由、全局 Provider、主题注入
├── features/<feature>/      # 一个功能一个目录
│   ├── presentation/        # pages/ widgets/ —— 只负责展示和交互
│   ├── application/         # 控制器/状态（Riverpod Notifier），调用用例
│   └── (domain/data 放到 packages，除非只此功能使用)
└── shared/                  # 跨功能但与业务相关的小组件（通用的必须下沉到 rec_ui）
```

规则：
- 页面（Page）只做组装：布局 + 组件 + 读取状态。不写业务判断、不直接访问数据库或平台 API。
- 业务逻辑写在用例（UseCase）或控制器里，可单元测试。
- 一个功能需要另一个功能的东西时，先把它下沉到 `shared/` 或 packages，禁止跨 feature 直接 import 内部文件。

## 3. 复用优先流程（每次新增功能都要走）

1. 列出这个功能要用到的函数、组件、数据操作。
2. 逐项搜索：`docs/COMPONENTS.md`、`rec_ui`、`rec_core/utils`、现有 feature。
3. 判断：
   - 已有且合适 → 直接使用；
   - 已有但不完全合适 → 通过参数扩展原组件（保持向后兼容），不要复制一份改；
   - 第二次出现相同代码 → 立即抽成函数或组件（Rule of Two）；
   - 完全没有 → 新建在正确的层，并登记到 `docs/COMPONENTS.md`。
4. 禁止复制粘贴超过 5 行的相同逻辑。

## 4. UI 组件规范

- **禁止硬编码**颜色、字号、间距、圆角、时长：一律使用 `rec_ui` 的 tokens（`AppColors`、`AppSpacing`、`AppRadius`、`AppTextStyles`，通过 `context.tokens` 读取）。
- 通用组件以 `Rec` 前缀命名（`RecButton`、`RecCard`、`RecEmptyState`），放在 `rec_ui`。
- 组件无业务、无状态管理依赖，数据通过参数传入，事件通过回调传出。
- 一个 Widget 的 `build` 超过约 60 行就拆分；一个文件超过约 300 行就拆分。
- 支持浅色/深色主题；所有用户可见文本走国际化（`l10n`），先中文，结构上支持多语言。
- **自适应而不是两套页面**：使用 `RecAdaptiveScaffold` 和断点（compact < 600、medium < 1024、expanded ≥ 1024）。手机用底部导航，电脑用侧边导航，页面内容组件共用。

## 5. 数据与同步规范

- 所有可同步实体必须包含：`id`（UUID v7）、`deviceId`、`createdAt`、`updatedAt`、`deletedAt`（软删除）、`version`。
- 时间统一存 UTC，展示时转本地时区。
- 本地 SQLite 与云端 PostgreSQL 表结构一致；同步策略为 Last-Write-Wins（按 `updatedAt`，相同时按 `deviceId` 决胜）。
- 视频文件不进数据库、不上云，只记录位置（`storageLocations`）和 SHA-256 指纹。
- 不采集收件人姓名、电话、地址；面单识别只保留单号。
- 上层只依赖 `rec_core` 中的 Repository 接口；具体实现在 `rec_data` 中通过依赖注入提供，可替换为内存实现用于测试和 UI 开发。

## 6. 平台能力规范

- 相机、录制、扫码、扫码枪、电子秤等平台能力，统一在 `rec_recorder` 中定义 Dart 抽象接口。
- 各平台实现：iOS/macOS（Swift，AVFoundation）、Android（Kotlin，CameraX）、Windows（C++，FFmpeg/Media Foundation）。
- 业务层只认接口；提供 `FakeRecorder` 用于 UI 开发和测试。

## 7. 状态管理与依赖

- 状态管理：Riverpod（`flutter_riverpod`，Notifier/AsyncNotifier）。
- 路由：`go_router`，路由常量集中定义。
- 引入新第三方库前先评估：是否已有库可满足、维护状态、是否支持四端。新增依赖写入本文件末尾的“依赖登记”。

## 8. 代码质量

- 开启严格 lint（`analysis_options.yaml`），提交前 `dart analyze` 零警告、`dart format` 已格式化。
- 命名：文件 `snake_case.dart`，类 `PascalCase`，私有成员 `_` 开头；布尔以 `is/has/can` 开头。
- 错误处理：领域层返回 `Result<T>`，不向 UI 抛原始异常；UI 统一用 `RecErrorView` 展示。
- 用例、工具函数、Repository 必须有单元测试；通用组件需要 Widget 测试或 Golden 测试。
- 注释写“为什么”，不写“做了什么”。

## 9. 依赖登记

| 库 | 用途 | 所在包 |
|---|---|---|
| flutter_riverpod | 状态管理 | recorder_app |
| go_router | 路由 | recorder_app |
| uuid | 生成 UUID v7 | rec_core |
| fake_async | 测试中控制计时器和虚拟时间（仅 dev） | recorder_app |
| gal | 保存视频到系统相册（`album:` 需 NSPhotoLibraryUsageDescription） | recorder_app |
| share_plus | 分享视频文件 | recorder_app |
| video_player | 详情页播放录像 | recorder_app |
| flutter_slidable | 证据库列表滑动操作 | recorder_app |
| wakelock_plus | 录制页保持亮屏 | recorder_app |
| flutter_tts | 语音播报单号 | recorder_app |

**内购不用第三方库**：`in_app_purchase` 各版本在旧 Xcode 上编译不过（新版头文件用
Xcode 15 的 `visionos` 平台宏，旧版要求 iOS 17.4 的 StoreKit 2 接口）。改为自己写
`ios/Runner/StoreKitBridge.swift`（StoreKit 1），Dart 侧 `NativeSubscriptionStore`
走 `recorder/iap` 方法通道和 `recorder/iap/events` 事件通道。
