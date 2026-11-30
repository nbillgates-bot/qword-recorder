import 'package:rec_core/rec_core.dart';

import 'recorder.dart';

/// 录制产出 → 录像元数据。手机端和电脑端保存录像都走这里，字段映射只有一份。
extension RecordingOutputMapper on RecordingOutput {
  Recording toRecording({
    required SyncMeta meta,
    required String trackingNo,
    required RecordingKind kind,
    required String operatorId,
    String? stationId,
  }) =>
      Recording(
        meta: meta,
        trackingNo: trackingNo,
        kind: kind,
        startedAt: startedAt.toUtc(),
        endedAt: endedAt.toUtc(),
        operatorId: operatorId,
        stationId: stationId,
        sizeBytes: sizeBytes,
        segmentHashes: segmentHashes,
        locations: [
          for (final p in segmentPaths)
            StorageLocation(
              kind: StorageKind.device,
              uri: p,
              holderDeviceId: meta.deviceId,
            ),
        ],
      );
}
