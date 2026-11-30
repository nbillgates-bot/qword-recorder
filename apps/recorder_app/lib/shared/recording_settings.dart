import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_recorder/rec_recorder.dart';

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
  @override
  RecordingSettings build() => const RecordingSettings();

  void setQuality(VideoQuality value) =>
      state = state.copyWith(quality: value);

  void setIdleTimeout(int minutes) =>
      state = state.copyWith(idleTimeoutMinutes: minutes);
}

final recordingSettingsProvider =
    NotifierProvider<RecordingSettingsNotifier, RecordingSettings>(
  RecordingSettingsNotifier.new,
);
