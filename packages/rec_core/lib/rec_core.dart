/// 领域层公共出口。其他包只通过本文件引用 rec_core，不直接 import src/。
library;

export 'src/entities/operator.dart';
export 'src/entities/recording.dart';
export 'src/entities/storage_location.dart';
export 'src/repositories/in_memory_recording_repository.dart';
export 'src/repositories/recording_query.dart';
export 'src/repositories/recording_repository.dart';
export 'src/result/result.dart';
export 'src/sync/sync_meta.dart';
export 'src/usecases/dashboard_stats.dart';
export 'src/usecases/search_recordings.dart';
export 'src/utils/formatters.dart';
export 'src/utils/media_path.dart';
export 'src/utils/storage_estimate.dart';
export 'src/utils/watermark.dart';
