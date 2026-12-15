import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recorder_app/features/library/application/photo_saver.dart';

/// 相册保存的结果映射。用户报过「提示保存成功、相册里没有」，
/// 所以这里逐条钉住：原生报什么状态就必须翻译成对应结论，不能一律当成功。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('recorder/photos');
  late Directory tmp;
  late File video;

  /// 原生侧要回什么状态，由每个用例设置。
  late Object? reply;
  Object Function()? thrower;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('photo_saver_test');
    video = File('${tmp.path}/clip.mp4')..writeAsBytesSync(const [0, 1, 2]);
    reply = null;
    thrower = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'saveVideo');
      final args = call.arguments as Map<Object?, Object?>;
      expect(args['path'], video.path);
      expect(args['album'], '收发录');
      final t = thrower;
      if (t != null) throw t();
      return reply;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    tmp.deleteSync(recursive: true);
  });

  Future<PhotoSaveOutcome> save() => const PhotoSaver(platform: TargetPlatform.iOS)
      .saveVideo(video.path, album: '收发录');

  test('原生回 saved 才是保存成功', () async {
    reply = {'status': 'saved', 'assetId': 'ABC'};
    expect(await save(), PhotoSaveOutcome.saved);
  });

  test('只选了部分照片：视频进了库但相册没建成，不能说保存成功', () async {
    reply = {'status': 'limited', 'assetId': 'ABC'};
    expect(await save(), PhotoSaveOutcome.limited);
  });

  test('没有权限', () async {
    reply = {'status': 'denied'};
    expect(await save(), PhotoSaveOutcome.denied);
  });

  test('空间不足', () async {
    reply = {'status': 'noSpace'};
    expect(await save(), PhotoSaveOutcome.noSpace);
  });

  test('原生回查发现 asset 不在库里 → failed', () async {
    reply = {'status': 'failed', 'message': '系统没有保存这段视频'};
    expect(await save(), PhotoSaveOutcome.failed);
  });

  test('状态缺失或无法识别时不能当成功', () async {
    reply = {'assetId': 'ABC'};
    expect(await save(), PhotoSaveOutcome.failed);
    reply = null;
    expect(await save(), PhotoSaveOutcome.failed);
  });

  test('通道抛异常也只是失败，不冒泡给页面', () async {
    thrower = () => PlatformException(code: 'BOOM', message: '炸了');
    expect(await save(), PhotoSaveOutcome.failed);
  });

  test('源文件不在时直接回 missing，不去调通道', () async {
    video.deleteSync();
    reply = {'status': 'saved'};
    expect(await save(), PhotoSaveOutcome.missing);
  });
}
