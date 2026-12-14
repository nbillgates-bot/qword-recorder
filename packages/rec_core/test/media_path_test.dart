import 'package:rec_core/rec_core.dart';
import 'package:test/test.dart';

void main() {
  const oldContainer =
      '/var/mobile/Containers/Data/Application/AAAAAAAA-1111/Documents';
  const newContainer =
      '/var/mobile/Containers/Data/Application/BBBBBBBB-2222/Documents';

  group('toPersistentPath', () {
    test('Documents 下的绝对路径转成相对', () {
      expect(
        toPersistentPath('$oldContainer/recordings/a.mp4', oldContainer),
        'docs:recordings/a.mp4',
      );
    });

    test('已经是相对路径时幂等', () {
      expect(
        toPersistentPath('docs:recordings/a.mp4', newContainer),
        'docs:recordings/a.mp4',
      );
    });

    test('不在 Documents 下的路径原样返回', () {
      expect(toPersistentPath('demo://local', newContainer), 'demo://local');
      expect(toPersistentPath('', newContainer), '');
    });

    test('同名前缀但不是子目录时不误伤', () {
      const sibling = '/var/mobile/Containers/Data/Application/X/Documents2/a.mp4';
      expect(toPersistentPath(sibling, oldContainer), sibling);
    });
  });

  group('normalizeStoredPath', () {
    test('旧绝对路径不需要知道旧容器也能修好', () {
      expect(
        normalizeStoredPath('$oldContainer/recordings/a.mp4'),
        'docs:recordings/a.mp4',
      );
    });

    test('已经是相对路径时幂等', () {
      expect(normalizeStoredPath('docs:recordings/a.mp4'), 'docs:recordings/a.mp4');
    });

    test('非 Documents 路径不动', () {
      expect(normalizeStoredPath('demo://local'), 'demo://local');
      expect(normalizeStoredPath(''), '');
    });
  });

  group('resolveMediaPath', () {
    test('相对路径用当前容器拼回', () {
      expect(
        resolveMediaPath('docs:recordings/a.mp4', newContainer),
        '$newContainer/recordings/a.mp4',
      );
    });

    test('旧版绝对路径换成新容器，这是升级后录像能重新找到的关键', () {
      expect(
        resolveMediaPath('$oldContainer/recordings/a.mp4', newContainer),
        '$newContainer/recordings/a.mp4',
      );
    });

    test('非 Documents 路径不动', () {
      expect(resolveMediaPath('demo://local', newContainer), 'demo://local');
      expect(resolveMediaPath('', newContainer), '');
    });

    test('往返一致', () {
      final relative = toPersistentPath('$oldContainer/recordings/a.mp4', oldContainer);
      expect(resolveMediaPath(relative, newContainer), '$newContainer/recordings/a.mp4');
    });
  });
}
