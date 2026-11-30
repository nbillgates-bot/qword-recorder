import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';

import '../../../app/providers.dart';
import '../../../shared/result_x.dart';

final dashboardStatsProvider = FutureProvider<DashboardStats>((ref) async {
  ref.watch(recordingChangesProvider);
  final result = await ref.watch(dashboardStatsUseCaseProvider).call();
  return result.unwrapOrThrow();
});

final recentRecordingsProvider = FutureProvider<List<Recording>>((ref) async {
  ref.watch(recordingChangesProvider);
  final result = await ref.watch(searchRecordingsProvider).call(limit: 5);
  return result.unwrapOrThrow();
});

final class HomeStorage {
  const HomeStorage({required this.snapshot, this.daysLeft});

  final StorageSnapshot snapshot;
  final int? daysLeft;
}

final homeStorageProvider = FutureProvider<HomeStorage>((ref) async {
  final snapshot = await ref.watch(deviceStorageProvider.future);
  final stats = await ref.watch(dashboardStatsProvider.future);
  return HomeStorage(
    snapshot: snapshot,
    daysLeft: estimateRemainingDays(
      freeBytes: snapshot.freeBytes,
      avgDailyBytes: stats.todayBytes,
    ),
  );
});
