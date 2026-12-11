import 'dart:io';

import 'package:flutter/services.dart';

import '../models/download_task.dart';

/// Reads a file the engine published, whatever form it came back in.
///
/// Below Android 10 the engine hands back a plain path and everything Dart
/// already does works. From Android 10 it publishes through MediaStore and the
/// only handle is a `content://` entry: the player takes that directly, but the
/// photo preview needs bytes and the share sheet needs a real path, so those
/// two go through the platform.
class SavedFileService {
  SavedFileService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.snapmedia.app/files';

  final MethodChannel _channel;

  /// The file behind [task], as bytes. Null when it cannot be read.
  Future<Uint8List?> readBytes(DownloadTask task) async {
    final location = task.location;
    if (location.isEmpty) return null;
    if (!task.isContentUri) {
      try {
        return await File(location).readAsBytes();
      } catch (_) {
        return null;
      }
    }
    try {
      return await _channel.invokeMethod<Uint8List>(
        'readBytes',
        <String, dynamic>{'uri': location},
      );
    } catch (_) {
      return null;
    }
  }

  /// A path the share sheet can hand to another app.
  ///
  /// A `content://` entry is copied into the app's cache first, because the
  /// share sheet only accepts real files. The copy goes away with the cache;
  /// it is the same bytes the user already has.
  Future<String?> shareablePath(DownloadTask task) async {
    final location = task.location;
    if (location.isEmpty) return null;
    if (!task.isContentUri) return location;
    try {
      return await _channel.invokeMethod<String>(
        'cachePath',
        <String, dynamic>{'uri': location, 'extension': task.container},
      );
    } catch (_) {
      return null;
    }
  }
}
