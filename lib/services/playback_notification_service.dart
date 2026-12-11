import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A control the user pressed on the system media notification.
enum PlaybackControl { play, pause, next, previous, stop }

/// Drives the Android media notification and its foreground service, so audio
/// keeps playing after the app leaves the screen and the user still has
/// transport controls.
///
/// Every call is a no-op anywhere the platform side is absent (tests, desktop,
/// web), and a platform failure never interrupts playback.
class PlaybackNotificationService {
  PlaybackNotificationService({
    MethodChannel? channel,
    this.supportedOverride,
  }) : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.snapmedia.app/playback';

  final MethodChannel _channel;

  /// Stands in for "is this an Android device" in tests.
  @visibleForTesting
  final bool? supportedOverride;

  bool _visible = false;
  bool _granted = false;
  Future<bool>? _permissionRequest;

  bool get isVisible => _visible;

  bool get isSupported {
    final override = supportedOverride;
    if (override != null) return override;
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid &&
          !Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  /// Routes presses on the notification back into the player.
  void bind({
    required void Function(PlaybackControl control) onControl,
    required void Function(Duration position) onSeek,
  }) {
    if (!isSupported) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onPlay':
          onControl(PlaybackControl.play);
          break;
        case 'onPause':
          onControl(PlaybackControl.pause);
          break;
        case 'onNext':
          onControl(PlaybackControl.next);
          break;
        case 'onPrevious':
          onControl(PlaybackControl.previous);
          break;
        case 'onStop':
          onControl(PlaybackControl.stop);
          break;
        case 'onSeek':
          final ms = (call.arguments as num?)?.toInt();
          if (ms != null && ms >= 0) {
            onSeek(Duration(milliseconds: ms));
          }
          break;
      }
      return null;
    });
  }

  /// Asks for POST_NOTIFICATIONS the first time audio needs the notification.
  /// Android 13 and later hide notifications, foreground service ones included,
  /// until the user grants it. Answering no is not fatal: the audio keeps
  /// playing, it just has no notification.
  Future<bool> ensureNotificationPermission() {
    if (!isSupported) return Future<bool>.value(false);
    return _permissionRequest ??= _requestPermission();
  }

  Future<bool> _requestPermission() async {
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestNotificationPermission');
      _granted = granted ?? false;
    } catch (e) {
      debugPrint('Notification permission could not be requested: $e');
      _granted = false;
    }
    return _granted;
  }

  /// Starts the notification, or updates it when it is already showing.
  Future<void> show({
    required String title,
    required String subtitle,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
    required bool canSkipNext,
    required bool canSkipPrevious,
  }) async {
    if (!isSupported) return;
    if (!_granted) {
      await ensureNotificationPermission();
    }
    try {
      await _channel.invokeMethod<void>('show', <String, Object?>{
        'title': title,
        'subtitle': subtitle,
        'isPlaying': isPlaying,
        'positionMs': position.inMilliseconds,
        'durationMs': duration.inMilliseconds,
        'canSkipNext': canSkipNext,
        'canSkipPrevious': canSkipPrevious,
      });
      _visible = true;
    } catch (e) {
      // A notification we cannot show must not stop the audio.
      debugPrint('Playback notification unavailable: $e');
    }
  }

  /// Takes the notification down and stops the foreground service.
  Future<void> hide() async {
    if (!isSupported || !_visible) return;
    _visible = false;
    try {
      await _channel.invokeMethod<void>('hide');
    } catch (e) {
      debugPrint('Playback notification could not be hidden: $e');
    }
  }
}
