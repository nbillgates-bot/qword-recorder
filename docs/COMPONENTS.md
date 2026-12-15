# 组件与函数登记表

新增任何函数、组件、用例前，先在这里搜索。新建后必须在对应分区登记一行。
已有但不完全合适的，通过参数扩展原组件，不要复制一份改。

## rec_core（纯 Dart，手机/电脑共用）

### 实体与值对象

| 名称 | 路径 | 用途 |
|---|---|---|
| `SyncMeta` / `IdGenerator` / `Clock` | src/sync/sync_meta.dart | 可同步实体公共字段（UUID v7、deviceId、软删除、version）；LWW 冲突判定 `isNewerThan` |
| `Recording` / `RecordingKind` / `RecordingTags` | src/entities/recording.dart | 录像元数据；`isDisputed`、`isSafelyBackedUp` |
| `StorageLocation` / `StorageKind` | src/entities/storage_location.dart | 视频存放位置（本机/局域网主机/网盘），`verifiedAt` 为空不得清理 |
| `Operator` | src/entities/operator.dart | 打包员 |
| `Result` / `Ok` / `Err` / `AppFailure` / `FailureCode` | src/result/result.dart | 统一结果类型 |

### Repository 与用例

| 名称 | 路径 | 用途 |
|---|---|---|
| `RecordingRepository` | src/repositories/recording_repository.dart | 录像元数据仓库接口 |
| `RecordingQuery` | src/repositories/recording_query.dart | 检索条件；`matches()` 是内存实现与 SQL 实现的语义基准 |
| `InMemoryRecordingRepository` | src/repositories/in_memory_recording_repository.dart | 测试 / UI 开发用实现 |
| `SearchRecordings` | src/usecases/search_recordings.dart | 检索（自动规范化单号） |
| `GetDashboardStats` / `DashboardStats` | src/usecases/dashboard_stats.dart | 首页今日统计 |

### 工具函数

| 名称 | 路径 | 用途 |
|---|---|---|
| `formatDuration` | src/utils/formatters.dart | mm:ss / h:mm:ss |
| `formatShortDateTime` | src/utils/formatters.dart | 列表时间 MM-dd HH:mm（跨年带年份） |
| `formatFullDateTime` | src/utils/formatters.dart | 水印/详情 yyyy-MM-dd HH:mm:ss |
| `formatBytes` | src/utils/formatters.dart | 文件大小 |
| `normalizeTrackingNo` / `isPlausibleTrackingNo` | src/utils/formatters.dart | 单号规范化与粗校验（所有扫码来源必经） |
| `StorageSnapshot` / `estimateRemainingDays` | src/utils/storage_estimate.dart | 存储占用与“还能录几天” |
| `buildWatermarkLines` / `ScanCodes` | src/utils/watermark.dart | 水印文字规则（预览与烧录共用）；停止码 |

## rec_recorder（录制能力）

| 名称 | 路径 | 用途 |
|---|---|---|
| `Recorder` | src/recorder.dart | 录制接口：预览、开始/结束/换水印/手电筒、扫码事件流 |
| `RecorderState` / `RecordingRequest` / `RecordingOutput` / `ScanEvent` / `VideoQuality` | src/recorder.dart | 接口数据类型 |
| `FakeRecorder` | src/fake_recorder.dart | 假实现，`simulateScan` 模拟扫码 |
| `RecordingOutputMapper.toRecording` | src/recording_output_mapper.dart | 录制产出 → Recording（字段映射唯一出处） |

## rec_ui（设计系统，无业务）

### Tokens 与主题

| 名称 | 路径 | 用途 |
|---|---|---|
| `AppColors` | src/tokens/colors.dart | 语义色（含 shipment/returnInspection/recording/preview） |
| `RecTone` | src/tokens/tone.dart | 语气色：`foreground` / `background` |
| `AppSpacing` / `AppRadius` / `AppDurations` / `AppIconSizes` | src/tokens/dimensions.dart | 尺寸 tokens |
| `AppBreakpoints` / `WindowSize` | src/tokens/dimensions.dart | 断点 compact/medium/expanded |
| `AppTextStyles` | src/tokens/typography.dart | 字体层级（`mono`、`metric` 等宽数字） |
| `AppTheme` | src/theme/app_theme.dart | 浅色/深色 ThemeData |
| `context.tokens` / `context.colors` / `context.windowSize` | src/theme/tokens_ext.dart | 读取 tokens |

### 组件

| 名称 | 用途 | 关键参数 |
|---|---|---|
| `RecButton` | 唯一按钮组件 | label, onPressed, icon, variant(primary/secondary/text/danger), size, isLoading, expand |
| `RecCard` | 卡片容器 | child, onTap, padding |
| `RecTag` | 状态标签 | label, tone, icon |
| `RecIconBadge` | 带底色图标 | icon, tone, size, isCircle |
| `RecStatTile` | 统计数字块 | label, value, hint, icon, tone, onTap |
| `RecSectionHeader` | 分组标题 | title, actionLabel, onAction |
| `RecListTile` | 列表行 | title, leading, subtitle(Widget), trailing, onTap, isMonoTitle |
| `RecEmptyState` / `RecErrorView` | 空状态 / 错误 | icon, title, message, action, tone |
| `RecSearchField` | 搜索框（可带扫码） | hint, controller, focusNode, onChanged, onSubmitted, onScan |
| `RecSegmented` / `RecSegment` | 分段切换 | segments, value, onChanged(null 即禁用) |
| `RecProgressBar` | 进度条 | value, label, trailing, tone |
| `showRecTextInputDialog` | 单行输入弹窗 | title, hint, initialValue, confirmLabel, cancelLabel |

### 布局

| 名称 | 用途 | 关键参数 |
|---|---|---|
| `RecAdaptiveScaffold` / `RecDestination` | 手机底部导航 / 电脑侧边导航 | destinations, selectedIndex, onSelect, body |
| `RecPageBody` | 内容区限宽 + 页边距 | child, padding |
| `RecAdaptiveGrid` | 按宽度自动列数 | children, minItemWidth, maxColumns |
| `RecGroupedList` | 卡片内分隔列表 | children, title |
| `RecTickerBuilder` | 定时重建（时钟、计时） | builder(context, now), interval |

## recorder_app/shared（跨功能、含业务）

| 名称 | 路径 | 用途 |
|---|---|---|
| `RecordingKindUi`（label/tone/icon） | shared/recording_kind_ui.dart | 录像类型的统一 UI 表现，禁止页面里各自 switch |
| `RecordingTile` | shared/recording_tile.dart | 录像列表行（首页、证据库、录制页共用）；默认点开 `RecordingDetailPage` |
| `RecordingDetailPage` | features/library/presentation/recording_detail_page.dart | 录像播放页：进页自动播放、底部四操作（存相册/纠纷/删除/分享）、同单号多段切换 |
| `Speaker` / `TtsSpeaker` / `SilentSpeaker` | shared/speaker.dart | 语音播报；识别到单号报尾号、重复单号提示。测试用静音实现 |
| `RecordingGuard` | app/recording_guard.dart | 录制防打扰：保持亮屏；来电/切后台时静默结束并保存当前段 |
| `AsyncValueView` | shared/async_value_view.dart | 加载/失败/数据三态 |
| `ResultUnwrap.unwrapOrThrow` | shared/result_x.dart | Result → FutureProvider |
| `RecordingSettings` / `recordingSettingsProvider` | shared/recording_settings.dart | 清晰度、无操作自动结束 |
| `RecordController` / `RecordSessionState` / `RecordPhase` | features/record/application/record_controller.dart | 全自动录制流程：进页面即开录 → 识别单号补水印 → 换单自动切段；`restart()` 再录一单 |
| `context.s` / `AppStrings` | l10n/ | 文案（禁止页面硬编码文字） |
| `AppRoutes` / `AppTabs` | app/routes.dart | 路由常量、`recordWith(kind)`、`libraryWith(keyword)`、`libraryScan`、`recordingDetail`、`paywall`、`privacy`、`terms`；导航序号 |
| `SubscriptionPlan` | features/subscription/domain/subscription_plan.dart | 月/季/年三档，商品 ID 与 App Store Connect 必须一致 |
| `SubscriptionStatus` | features/subscription/domain/subscription_status.dart | 会员状态：按 `expiresAt` 判有效，不存第二份 bool |
| `SubscriptionStore` / `SubscriptionOffer` / `PurchaseEvent` / `StoreEntitlement` | features/subscription/domain/subscription_store.dart | 商店抽象；`StoreEntitlement` 是商店确认的权益（真实到期时间），第三方类型不外泄到业务层 |
| `NativeSubscriptionStore` | features/subscription/application/native_subscription_store.dart | 走 StoreKit 桥接的实现（`recorder/iap`） |
| `SubscriptionController` / `subscriptionProvider` / `isSubscribedProvider` / `lastPurchaseEventProvider` | features/subscription/application/subscription_controller.dart | 订阅状态、落盘、购买结果发布；`refreshEntitlement()` 按商店权益对齐到期时间 |
| `PaywallPage` | features/subscription/presentation/paywall_page.dart | 三档价格 + 恢复购买；买成 `pop(true)` 让原操作继续 |
| `ensureSubscribed(context, ref)` | features/subscription/application/subscription_gate.dart | 会员能力唯一入口：已订阅直接放行，未订阅跳订阅页，买成继续、取消中止。保存到相册、分享都调用它，禁止页面里再写一份判断 |
| `StoreKitBridge` | ios/Runner/StoreKitBridge.swift | 原生内购桥接（StoreKit 2）：查商品/买/恢复/权益查询/事件上报，到期时间与退款撤销以交易为准 |
| `PhotoSaver` / `PhotoSaveOutcome` / `photoSaverProvider` | features/library/application/photo_saver.dart | 保存视频到相册；iOS 走 PhotoKit 桥接，其它平台走 gal；结果区分已存/只选了部分照片/无权限/空间不足 |
| `PhotoSaverBridge` | ios/Runner/PhotoSaver.swift | 原生相册保存（通道 `recorder/photos`）：授权分级、建相册、回查 asset 是否真的入库 |
| `LegalPage` / `LegalDocument` | features/legal/ | App 内隐私政策 / 用户协议，订阅页底部可随时打开；路由 `/privacy`、`/terms` |
| `appVersionProvider` | app/providers.dart | 安装包版本号（package_info_plus），设置页「版本」用它 |

## recorder_app/app/providers.dart（依赖注入点）

`clockProvider`、`deviceIdProvider`、`recordingRepositoryProvider`、`recorderProvider`、`searchRecordingsProvider`、`dashboardStatsUseCaseProvider`、`recordingChangesProvider`、`deviceStorageProvider`、`operatorNameProvider`、`demoScanProvider`、`appVersionProvider`。
替换为 SQLite / 真实录制器时只改这里。
