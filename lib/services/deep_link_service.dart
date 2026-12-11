import 'package:flutter/services.dart';

/// The native side of link intake: the link the app was launched with, and
/// links that arrive while it is already running.
///
/// The native side (`IntentLinks`, `MainActivity`) keeps the launch link until
/// it is asked for, so a cold start and a warm one deliver the same way.
class DeepLinkService {
  DeepLinkService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.snapmedia.app/deep_link';
  static const String _initialMethod = 'getInitialLink';
  static const String _onLinkMethod = 'onLink';

  final MethodChannel _channel;

  /// The link the app was launched with, or null. Read once, then cleared.
  Future<String?> initialLink() async {
    try {
      final link = await _channel.invokeMethod<String>(_initialMethod);
      return _clean(link);
    } on MissingPluginException {
      // No native side: a test, or a platform that does not have deep links.
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Registers [handle] for links that arrive while the app is running.
  void onLink(void Function(String url) handle) {
    _channel.setMethodCallHandler((call) async {
      if (call.method != _onLinkMethod) return null;
      final arguments = call.arguments;
      final url = _clean(arguments is String ? arguments : null);
      if (url != null) handle(url);
      return null;
    });
  }

  static String? _clean(String? raw) {
    final text = (raw ?? '').trim();
    return text.isEmpty ? null : text;
  }
}
