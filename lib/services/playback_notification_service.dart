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
  PlaybackNotificationService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.snapmedia.app/playback';

  final MethodChannel _channel;
  bool _visible = false;

  bool get isVisible => _visible;

  bool get isSupported {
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
        case 'onPause':
          onControl(PlaybackControl.pause);
        case 'onNext':
          onControl(PlaybackControl.next);
        case 'onPrevious':
          onControl(PlaybackControl.previous);
        case 'onStop':
          onControl(PlaybackControl.stop);
        case 'onSeek':
          final ms = (call.arguments as num?)?.toInt();
          if (ms != null && ms >= 0) {
            onSeek(Duration(milliseconds: ms));
          }
      }
      return null;
    });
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
