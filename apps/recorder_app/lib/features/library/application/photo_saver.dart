import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';

/// 一次保存到相册的结果。必须是「真的存进去了」才回 [saved]：
/// 早先的实现只要相册那一步没报错就算成功，用户看到提示却找不到视频。
enum PhotoSaveOutcome {
  /// 视频已入库，并加进了相册。
  saved,

  /// 视频已入库，但因为系统只允许访问部分照片，相册没建成。
  limited,

  /// 没有相册权限。
  denied,

  /// 本地源文件不在了。
  missing,

  /// 手机空间不足。
  noSpace,

  /// 其它失败。
  failed,
}

final photoSaverProvider = Provider<PhotoSaver>((_) => const PhotoSaver());

/// 保存视频到系统相册。
///
/// iOS 走自己的 PhotoKit 实现（见 ios/Runner/PhotoSaver.swift），它能把
/// 「权限不足 / 只选了部分照片 / 真的存好了」区分开，并在保存后回查一次。
/// 其它平台仍用 gal，Android 的 MediaStore 插入没有这类坑。
final class PhotoSaver {
  const PhotoSaver({MethodChannel? channel, TargetPlatform? platform})
      : _channel = channel ?? const MethodChannel('recorder/photos'),
        _platform = platform;

  final MethodChannel _channel;
  final TargetPlatform? _platform;

  Future<PhotoSaveOutcome> saveVideo(
    String path, {
    required String album,
  }) async {
    if (!File(path).existsSync()) return PhotoSaveOutcome.missing;
    final platform = _platform ??
        (kIsWeb ? TargetPlatform.android : defaultTargetPlatform);
    if (platform == TargetPlatform.iOS) return _saveWithPhotos(path, album);
    return _saveWithGal(path, album);
  }

  Future<PhotoSaveOutcome> _saveWithPhotos(String path, String album) async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>(
        'saveVideo',
        {'path': path, 'album': album},
      );
      return switch (raw?['status']) {
        'saved' => PhotoSaveOutcome.saved,
        'limited' => PhotoSaveOutcome.limited,
        'denied' => PhotoSaveOutcome.denied,
        'missing' => PhotoSaveOutcome.missing,
        'noSpace' => PhotoSaveOutcome.noSpace,
        'failed' => PhotoSaveOutcome.failed,
        _ => PhotoSaveOutcome.failed,
      };
    } on MissingPluginException {
      // 通道没注册（旧安装包）时退回 gal，别让用户什么都存不了。
      return _saveWithGal(path, album);
    } on PlatformException catch (e) {
      debugPrint('保存到相册失败：${e.code} ${e.message}');
      return PhotoSaveOutcome.failed;
    }
  }

  Future<PhotoSaveOutcome> _saveWithGal(String path, String album) async {
    try {
      await Gal.putVideo(path, album: album);
      return PhotoSaveOutcome.saved;
    } on GalException catch (e) {
      return switch (e.type) {
        GalExceptionType.accessDenied => PhotoSaveOutcome.denied,
        GalExceptionType.notEnoughSpace => PhotoSaveOutcome.noSpace,
        _ => PhotoSaveOutcome.failed,
      };
    } on Object catch (e) {
      debugPrint('保存到相册失败：$e');
      return PhotoSaveOutcome.failed;
    }
  }
}
