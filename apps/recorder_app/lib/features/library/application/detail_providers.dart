import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';

import '../../../app/providers.dart';
import '../../../shared/result_x.dart';

/// 当前正在看的录像。详情页是盖在列表上的全屏页，用路由 extra 传对象，
/// 但页内切换片段需要共享这个状态，所以放成 Notifier。
class CurrentRecordingNotifier extends Notifier<Recording?> {
  @override
  Recording? build() => null;

  void set(Recording recording) => state = recording;
}

final currentRecordingProvider =
    NotifierProvider<CurrentRecordingNotifier, Recording?>(
      CurrentRecordingNotifier.new,
    );

/// 同一单号的全部录像，最新的在前。一个单号可以有多段（补录、退货）。
final segmentsProvider = FutureProvider<List<Recording>>((ref) async {
  final current = ref.watch(currentRecordingProvider);
  if (current == null || current.trackingNo.isEmpty) return <Recording>[];
  // 数据变化（标记纠纷、删除）后要重新取。
  ref.watch(recordingChangesProvider);
  final result = await ref
      .watch(recordingRepositoryProvider)
      .findByTrackingNo(current.trackingNo);
  return result.unwrapOrThrow();
});
