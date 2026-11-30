import 'package:rec_core/rec_core.dart';
import 'package:test/test.dart';

void main() {
  group('formatDuration', () {
    test('分钟秒', () => expect(formatDuration(const Duration(seconds: 75)), '01:15'));
    test('超过一小时', () {
      expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    });
    test('负数按 0', () => expect(formatDuration(const Duration(seconds: -5)), '00:00'));
  });

  group('formatBytes', () {
    test('0', () => expect(formatBytes(0), '0 B'));
    test('字节', () => expect(formatBytes(512), '512 B'));
    test('MB', () => expect(formatBytes(35 * 1024 * 1024), '35.0 MB'));
  });

  group('normalizeTrackingNo', () {
    test('去空格连字符并大写', () {
      expect(normalizeTrackingNo(' sf 1234-5678 90 '), 'SF1234567890');
    });
    test('粗校验', () {
      expect(isPlausibleTrackingNo('SF1234567890'), isTrue);
      expect(isPlausibleTrackingNo('123'), isFalse);
    });
  });
}
