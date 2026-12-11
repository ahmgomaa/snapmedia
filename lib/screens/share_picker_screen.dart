import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../l10n/l10n.dart';
import '../models/media_item.dart';
import '../services/extractor_service.dart';
import '../theme/app_theme.dart';
import '../widgets/format_picker_sheet.dart';

/// The share target's screen: a link arrived from another app, so resolve it
/// and open the app's own quality sheet over the sending app.
///
/// The sheet is the same widget Home and Link show, so the choice is the same
/// decision in both places. The download still goes through the native queue.
class SharePickerScreen extends StatefulWidget {
  const SharePickerScreen({super.key, required this.link});

  final String link;

  @override
  State<SharePickerScreen> createState() => _SharePickerScreenState();
}

class _SharePickerScreenState extends State<SharePickerScreen> {
  bool _opened = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolveAndOpen());
  }

  Future<void> _resolveAndOpen() async {
    final extractor = context.read<ExtractorService>();
    try {
      final result = await extractor.resolve(widget.link);
      final site = ExtractorSites.match(widget.link);
      final item = result.toMediaItem(
        siteName: site?.name ?? '',
        url: widget.link,
      );
      if (!mounted) return;
      if (item == null) {
        setState(() => _error = context.l10n.noStreamsFound);
        return;
      }
      await _openSheet(item);
    } on ExtractorException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  Future<void> _openSheet(MediaItem item) async {
    if (_opened || !mounted) return;
    _opened = true;
    await FormatPickerSheet.show(
      context,
      item: item,
      onDownloadStarted: ShareBridge.close,
    );
    // The sheet was dismissed. If nothing was queued, the share is over: leave
    // rather than sit on an empty translucent screen.
    if (mounted) await ShareBridge.close();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: const Color(0xB3000000),
      body: Center(
        child: _error == null
            ? const CircularProgressIndicator(color: AppTheme.primaryRed)
            : Padding(
                padding: const EdgeInsets.all(AppTheme.space24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: theme.colorScheme.error,
                      size: 32,
                    ),
                    const SizedBox(height: AppTheme.space12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppTheme.space16),
                    FilledButton(
                      onPressed: ShareBridge.close,
                      child: Text(context.l10n.close),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// The share activity's side of the conversation: tell it the choice is done
/// so the translucent screen closes.
class ShareBridge {
  ShareBridge._();

  static const MethodChannel _channel =
      MethodChannel('com.snapmedia.app/share');

  /// The link this process was started with, or an empty string.
  static Future<String> initialLink() async {
    try {
      final link = await _channel.invokeMethod<String>('initialLink');
      return (link ?? '').trim();
    } on MissingPluginException {
      return '';
    } on PlatformException {
      return '';
    }
  }

  static Future<void> close() async {
    try {
      await _channel.invokeMethod<void>('close');
    } on MissingPluginException {
      // Not a share launch: nothing to close.
    } on PlatformException {
      // The activity is already gone.
    }
  }
}
