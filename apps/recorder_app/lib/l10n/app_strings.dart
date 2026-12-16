/// 用户可见文案。先只有中文；结构上按语言实例化，后续可替换为 gen-l10n。
/// 新增文案前先搜一下这里有没有能复用的。
final class AppStrings {
  const AppStrings._();

  static const zh = AppStrings._();

  String get appName => '收发录';

  // 导航
  String get navHome => '首页';
  String get navRecord => '录制';
  String get navLibrary => '证据库';
  String get navSettings => '设置';

  // 录像类型
  String get kindShipment => '发货';
  String get kindReturn => '退货';
  String get tagDisputed => '纠纷中';
  String get tagBackedUp => '已备份';
  String get tagLocalOnly => '仅本机';

  // 首页
  String get homeGreeting => '收发录';
  String get homeSubtitle => '打包拆包全程自动录像，全程存证据';
  String get summaryToday => '今日';
  String get summaryShipment => '发';
  String get summaryReturn => '退';
  String get startShipment => '开始发货录像';
  String get startReturn => '开始收货录像';
  String get startShipmentHint => '点击开始全自动录制打包视频，自动识别单号并保存视频';
  String get startReturnHint => '点击开始全自动录制拆包视频，自动识别单号并保存视频';
  String get recentRecordings => '最近录像';
  String get viewAll => '查看全部';
  String get storageTitle => '本机存储';
  String storageDaysLeft(int days) => '按当前单量约可再录 $days 天';
  String storageUsed(String used, String total) => '已用 $used / $total';

  // 证据库
  String get searchHint => '输入或扫描单号';
  String get scanTooltip => '扫码查找';
  String get filterDisputed => '纠纷中';
  String get filterDisputedAll => '纠纷';
  String get emptyDisputedTitle => '暂无纠纷录像';
  String get emptyDisputedMessage => '在录像详情里可以把某段标记为纠纷证据';
  String get filterAll => '全部';
  String get onlyDisputed => '只看纠纷中';
  String get emptyLibraryTitle => '还没有录像';
  String get emptyLibraryMessage => '扫描快递面单即可自动开始录制';
  String get noResultTitle => '没有找到该单号的录像';
  String get noResultMessage => '请检查单号，或换个筛选条件';

  // 录制
  String get recordReady => '等待面单';
  String get recordRecording => '录制中';
  String get recordIdleHint => '把快递面单条码对准镜头，识别到单号后自动开始录制';
  String get recordPreviewHint => '连续录像已经开启，摄像头识别到新面单条码自动开始新录像，支持所有大陆面单号';
  String get recordWaitingHint => '面单贴近日镜头，识别到单号即自动开录';
  String get recordAutoSplitHint => '换下一个包裹时，扫到新面单会自动结束上一单并开始录新的一单';
  String get recordModeLocked => '录制中不能切换模式';
  String get recordStop => '结束录制';
  String get recordTorch => '手电筒';
  String get lensUltraWide => '超广角';
  String get lensWide => '广角';
  String get lensTelephoto => '长焦';
  String get switchCamera => '翻转摄像头';
  String get recordStartNow => '开始录制';
  String get recordKeepAwakeHint => '录制中屏幕不会自动熄灭，来电会中止录制';
  String get recordAimAtLabel => '把面单对准镜头，识别到单号会自动开录';
  String get recordSimulateScan => '模拟扫码';
  String get recordManualInput => '手动输入单号';
  String get recordManualInputHint => '输入或扫描单号，回车即开录';
  String get recordInjectLabel => '注入测试面单';
  String get recordSessionList => '本次录制';
  String get recordSessionEmpty => '本次还没有录像';
  String get recordNoCamera => '相机预览';
  String get recordCameraStarting => '正在启动相机';
  String recordSaved(String no) => '已保存 $no';
  String recordAutoStopped(String no) => '长时间无操作，已自动结束并保存 $no';
  String recordInvalidCode(String raw) => '无法识别的单号：$raw';
  String recordDuplicate(String no) => '重复录像：$no';
  /// 语音播报：识别到新单号。
  String speakStart(String no) => '尾号${_tail(no)}开始录制';
  /// 语音播报：该单号已有录像。
  String get speakDuplicate => '重复录像';
  /// 语音播报：点了首页「开始发货录像」，准备对着快递面单拍。
  String get speakShipmentReady => '准备就绪，请对准快递面单条形码开始收货录像';
  /// 语音播报：点了首页「开始收货录像」，准备对着退货包裹面单拍。
  String get speakReturnReady => '准备就绪，请对准退货包裹面单条形码开始收货录像';
  String _tail(String no) =>
      no.length <= 4 ? no : no.substring(no.length - 4);
  String recordFailed(String no) => '录制失败：$no';

  // 录制中切换页面
  String get leaveRecordingTitle => '还在录制';
  String get leaveRecordingMessage => '当前包裹还在录制，离开这一页会中断这次录制。要怎么处理？';
  String get leaveStopRecording => '停止录制并离开';
  String get leaveKeepRecording => '保持录制并离开';

  // 录像详情
  String get videoDetailTitle => '录像信息';
  String get videoUntitled => '未识别单号';
  String get videoTrackingNo => '快递单号';
  String get videoKindLabel => '类型';
  String get videoStartedAt => '录制时间';
  String get videoDuration => '时长';
  String get videoSize => '文件大小';
  String get videoFingerprint => '视频指纹';
  String get videoFingerprintMissing => '未生成';
  String get videoNoLocalCopy => '这段录像的本机文件已不在，无法播放';
  String get videoFileMissing => '视频文件不见了，可能已被清理';
  String get videoCannotPlay => '视频无法播放';
  String get videoDelete => '删除';

  /// 二次确认态：第一次点删除只是切到这个文案，再点一次才真删。
  String get videoConfirmDelete => '确认删除';
  String get videoSaveToGallery => '保存到相册';
  String get videoShare => '分享';
  String get videoMarkDisputed => '标记为纠纷';
  String get videoUnmarkDisputed => '取消纠纷标记';
  String get videoDeleteTitle => '删除这段录像？';
  String get videoDeleteMessage => '视频文件会从本机删除，删除后无法恢复。';
  String get videoDeleted => '已删除';
  String get videoSavedToGallery => '已保存到相册';
  String get videoSaveFailed => '保存失败';
  String get videoSavePermissionDenied => '没有相册权限，请到系统设置里允许“收发录”添加照片';
  String get videoSaveLimited =>
      '视频已保存，但没能放进“收发录”相册：系统里只允许访问部分照片。到「设置 > 收发录 > 照片」改成「所有照片」后再存一次，相册里就能直接找到';
  String get videoSaveNoSpace => '手机存储空间不足，无法保存到相册';
  String get videoShareFailed => '分享失败';
  String get videoMarkedDisputed => '已标记为纠纷';
  String get videoUnmarkedDisputed => '已取消纠纷标记';
  String get videoSegmentsTitle => '该单号的全部录像';

  // 订阅
  String get proTitle => '收发录 Pro';
  String get proSubtitle => '保存到相册、分享是会员功能';
  String get proFeatureSave => '把举证视频保存到系统相册，或分享到微信';
  String get proFeatureKeep => '原始画质 + 视频指纹，随时可导出';
  String get proFeatureSupport => '支持小团队长期留证';
  String get proMonthly => '按月';
  String get proQuarterly => '按季度';
  String get proYearly => '按年';
  String get proYearlyHint => '最划算';
  String proPerMonth(String price) => '折合每月 $price';
  String get proSubscribe => '订阅';
  String get proRestore => '恢复购买';
  String get proCurrentPlan => '当前订阅';
  String proExpiresAt(String date) => '有效期至 $date';
  String get proPending => '正在等待商店确认…';
  String get proGranted => '订阅成功，会员功能已解锁';
  String get proCanceled => '已取消购买';
  String get proFailed => '购买失败，请稍后再试';
  String get proUnavailable => '当前设备不支持内购，或商品还未上架';
  String get proAlreadyActive => '你已经是会员';
  String get proPaywallTitle => '订阅后才能保存和分享';
  String get proPaywallMessage => '录像是本机证据，导出到相册或发给对方才能当证据用。订阅 Pro 即可保存和分享。';
  String get proRestored => '已恢复购买';
  String get proNothingToRestore => '没有找到可恢复的购买';
  String get proRevoked => '订阅已失效（已退款或已到期），会员功能已关闭';
  String get proTerms =>
      '订阅会自动续期：除非在当前订阅期结束前 24 小时取消，否则会自动扣费续订。'
      '费用从你的 Apple ID 账户扣除，可随时在「设置 > Apple ID > 订阅」里管理或取消。';
  String get legalPrivacy => '隐私政策';
  String get legalTerms => '用户协议';
  String get legalFooter => '最近更新：2026 年 12 月。有问题请联系 support@qword.com。';

  /// 隐私政策分节。长文按节拆开，手机上才好读。
  List<({String title, String body})> get privacySections => const [
        (
          title: '我们只留取证需要的东西',
          body: 'App 会记录快递单号、录像时间和视频文件本身。'
              '面单上的收件人姓名、电话、地址一律不采集、不保存，识别时也不做文字识别，只读条码里的单号。',
        ),
        (
          title: '视频存在你手机上',
          body: '录像只写在本机的 App 目录里，不会自动上传到任何服务器，也不经过我们的服务器。'
              '只有你自己点「保存到相册」或「分享」时，视频才会离开本机，目标由你选择。',
        ),
        (
          title: '用到的系统权限',
          body: '相机：录制打包/拆包过程。'
              '麦克风：同步录下现场声音，还原当时对话。'
              '相册（仅新增）：把举证视频放进系统相册的“收发录”相册。'
              '以上权限都可以在系统设置里随时关闭，关闭后对应的功能不可用，其他功能不受影响。',
        ),
        (
          title: '订阅与支付',
          body: '订阅由 Apple 的内购系统处理，我们不接触、也不保存你的支付信息。'
              '我们只能拿到“某个商品当前是否有效、到期时间”这类权益信息，用它判断能否保存到相册。',
        ),
        (
          title: '没有广告和第三方追踪',
          body: 'App 不接入广告 SDK，不做用户画像，不把使用数据卖给任何人。'
              '视频指纹（SHA-256）只在本机计算并记录，用于证明视频未被改动。',
        ),
        (
          title: '删除与保留',
          body: '在证据库里删除一段录像，会连同视频文件一起从本机删除，无法恢复。'
              '卸载 App 会带走全部本机数据（包括已保存的录像记录，但不会删除你已经存进系统相册的那份）。',
        ),
        (
          title: '联系我们',
          body: '隐私相关问题发邮件到 support@qword.com。',
        ),
      ];

  /// 用户协议分节。
  List<({String title, String body})> get termsSections => const [
        (
          title: '服务内容',
          body: '「收发录」是一款本机运行的录像取证工具：识别面单条码后自动录制打包、拆包过程，'
              '把视频按单号保存，方便在售后纠纷中出示。录像由你的设备产生，我们不参与、也无法干预录制内容。',
        ),
        (
          title: '订阅与自动续期',
          body: '保存到相册是会员功能，提供按月、按季度、按年三档订阅。'
              '订阅会自动续期：除非在当前订阅期结束前 24 小时取消，否则 Apple 会自动扣费续订。'
              '费用从你的 Apple ID 账户扣除，可随时在「设置 > Apple ID > 订阅」里查看、管理或取消。'
              '取消后，已付费用对应的剩余有效期仍然有效。',
        ),
        (
          title: '退款',
          body: '退款由 Apple 按 App Store 的规则处理，我们无权直接退款。'
              '如需申请，请到 reportaproblem.apple.com 提交。',
        ),
        (
          title: '使用规范',
          body: '你承诺只把本 App 用于合法用途：录制自己的经营过程、保留真实交易证据。'
              '不得用它偷拍他人隐私、伪造证据或从事违法活动。因违法使用产生的后果由使用者承担。',
        ),
        (
          title: '数据与风险提示',
          body: '录像只存在本机，手机丢失、损坏、卸载 App 或被系统清理都可能造成录像丢失。'
              '重要录像请及时「保存到相册」或分享备份。我们不承担因未备份导致证据丢失的责任。',
        ),
        (
          title: '协议变更',
          body: '功能或规则调整时我们会更新本协议，并在 App 内展示最新版本。'
              '继续使用即视为接受更新后的协议。有疑问请联系 support@qword.com。',
        ),
      ];

  // 设置
  String get settingsSubscription => '会员订阅';
  String get defaultOperatorName => '打包员A';
  String get settingsOperator => '打包员';
  String get settingsOperatorName => '当前打包员';
  String get editOperatorTitle => '修改打包员';
  String get settingsRecording => '录制';
  String get settingsQuality => '清晰度';
  String get quality720 => '720P 省空间';
  String get quality1080 => '1080P 更清晰';
  String get settingsIdleTimeout => '无操作自动结束';
  String minutes(int n) => '$n 分钟';
  String get settingsStorage => '存储与备份';
  String get settingsLanBackup => '备份到电脑';
  String get settingsCloudDrive => '备份到网盘';
  String get settingsAutoClean => '确认备份后自动清理本机';
  String get settingsCleanOrphans => '清理残留文件';
  String get settingsCleanOrphansHint => '录制中断留下的半截文件，清掉不占空间';
  String cleanOrphansFound(int files, String size) => '发现 $files 个残留文件，共 $size';
  String get cleanOrphansNone => '没有需要清理的残留文件';
  String cleanOrphansDone(int files, String size) => '已清理 $files 个文件，腾出 $size';
  String get cleanOrphansFailed => '清理失败，请稍后再试';
  String get settingsEvidence => '证据';
  String get settingsFingerprint => '视频指纹（SHA-256）';
  String get settingsFingerprintDesc => '录完自动计算，用于证明视频没有被改动';
  String get settingsDebug => '调试';
  String get settingsDebugOverlay => '显示识别框与变焦';
  String get settingsDebugOverlayDesc => '用于验证自动识别面单和自动放大';
  String get settingsAbout => '关于';
  String get settingsVersion => '版本';
  String get comingSoon => '即将推出';
  String get enabled => '已开启';

  // 通用
  String get loadFailed => '加载失败';
  String get retry => '重试';
  String get confirm => '确定';
  String get cancel => '取消';
}
