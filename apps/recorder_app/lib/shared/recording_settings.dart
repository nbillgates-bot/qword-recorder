import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_recorder/rec_recorder.dart';

import '../app/providers.dart';

/// 录制设置。录制页读取、设置页修改，所以放在 shared 而不是某个 feature 里。
final class RecordingSettings {
  const RecordingSettings({
    this.quality = VideoQuality.p1080,
    this.idleTimeoutMinutes = 3,
  });

  static const idleTimeoutOptions = [1, 3, 5, 10];

  final VideoQuality quality;

  /// 录制中多久没有新的扫码就自动结束，防止最后一单一直录下去。
  final int idleTimeoutMinutes;

  RecordingSettings copyWith({VideoQuality? quality, int? idleTimeoutMinutes}) =>
      RecordingSettings(
        quality: quality ?? this.quality,
        idleTimeoutMinutes: idleTimeoutMinutes ?? this.idleTimeoutMinutes,
      );
}

class RecordingSettingsNotifier extends Notifier<RecordingSettings> {
  static const _qualityKey = 'settings.quality';
  static const _idleKey = 'settings.idleTimeoutMinutes';

  @override
  RecordingSettings build() {
    // 设置必须落盘，否则每次更新 App 用户改过的选项全被重置回默认值。
    // 用微任务读取：build 要同步返回，读完再覆盖一次状态。
    Future.microtask(_load);
    return const RecordingSettings();
  }

  Future<void> _load() async {
    try {
      final db = ref.read(databaseProvider);
      final quality = await db.readSetting(_qualityKey);
      final idle = await db.readSetting(_idleKey);
      final minutes = int.tryParse(idle ?? '');
      state = state.copyWith(
        quality: VideoQuality.values.firstWhere(
          (q) => q.name == quality,
          orElse: () => state.quality,
        ),
        idleTimeoutMinutes:
            RecordingSettings.idleTimeoutOptions.contains(minutes)
                ? minutes
                : state.idleTimeoutMinutes,
      );
    } on Object {
      // 读不到就用默认值，不影响录制。
    }
  }

  void setQuality(VideoQuality value) {
    state = state.copyWith(quality: value);
    _persist(_qualityKey, value.name);
  }

  void setIdleTimeout(int minutes) {
    state = state.copyWith(idleTimeoutMinutes: minutes);
    _persist(_idleKey, '$minutes');
  }

  void _persist(String key, String value) {
    try {
      ref.read(databaseProvider).writeSetting(key, value);
    } on Object {
      // 写失败只是下次启动回到默认值，不打断当前的录制流程。
    }
  }
}

final recordingSettingsProvider =
    NotifierProvider<RecordingSettingsNotifier, RecordingSettings>(
  RecordingSettingsNotifier.new,
);
