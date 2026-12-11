import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/media_item.dart';
import '../services/download_manager_service.dart';
import '../services/open_media_api_service.dart';
import '../services/vault_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'media_thumbnail.dart';

class FormatPickerSheet extends StatefulWidget {
  const FormatPickerSheet({
    super.key,
    required this.item,
    this.onDownloadStarted,
  });

  final MediaItem item;
  final VoidCallback? onDownloadStarted;

  static Future<void> show(
    BuildContext context, {
    required MediaItem item,
    VoidCallback? onDownloadStarted,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => FormatPickerSheet(
        item: item,
        onDownloadStarted: onDownloadStarted,
      ),
    );
  }

  @override
  State<FormatPickerSheet> createState() => _FormatPickerSheetState();
}

class _FormatPickerSheetState extends State<FormatPickerSheet> {
  late MediaItem _resolvedItem;
  bool _loadingFormats = false;
  String? _selectedFormatId;
  bool _saveToPrivate = false;

  @override
  void initState() {
    super.initState();
    _resolvedItem = widget.item;
    if (_resolvedItem.formats.isNotEmpty) {
      _selectedFormatId = _resolvedItem.formats.first.id;
    } else {
      _resolveDynamicFormats();
    }
  }

  Future<void> _resolveDynamicFormats() async {
    setState(() => _loadingFormats = true);
    final api = context.read<OpenMediaApiService>();
    final updated = await api.resolveFormats(widget.item);
    if (!mounted) return;
    setState(() {
      _resolvedItem = updated;
      _loadingFormats = false;
      if (_resolvedItem.formats.isNotEmpty) {
        _selectedFormatId = _resolvedItem.formats.first.id;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vault = context.watch<VaultService>();
    final audioOptions =
        _resolvedItem.formats.where((f) => f.isAudio).toList();
    final videoOptions =
        _resolvedItem.formats.where((f) => !f.isAudio).toList();

    final selectedOption = _resolvedItem.formats
        .where((f) => f.id == _selectedFormatId)
        .firstOrNull;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.48,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.dividerColor.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  MediaThumbnail(
                    thumbnailUrl: _resolvedItem.thumbnailUrl,
                    isAudio: _resolvedItem.isAudioOnly,
                    width: 84,
                    height: 52,
                    borderRadius: 10,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _resolvedItem.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_resolvedItem.author} • ${_resolvedItem.sourceName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.textTheme.bodySmall?.color
                                ?.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loadingFormats
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 12),
                            Text('Fetching available formats...'),
                          ],
                        ),
                      ),
                    )
                  : _resolvedItem.formats.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'No directly downloadable MP4/MP3/WebM streams were found for this item.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          children: [
                            if (audioOptions.isNotEmpty) ...[
                              _sectionHeader(
                                context,
                                icon: Icons.headphones_rounded,
                                title: 'Music & Audio',
                                accentColor: AppTheme.accentGold,
                              ),
                              const SizedBox(height: 8),
                              _buildFormatGrid(audioOptions),
                              const SizedBox(height: 18),
                            ],
                            if (videoOptions.isNotEmpty) ...[
                              _sectionHeader(
                                context,
                                icon: Icons.videocam_rounded,
                                title: 'Video Resolution',
                                accentColor: AppTheme.primaryRed,
                              ),
                              const SizedBox(height: 8),
                              _buildFormatGrid(videoOptions),
                              const SizedBox(height: 16),
                            ],
                            Material(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(14),
                              clipBehavior: Clip.antiAlias,
                              child: SwitchListTile(
                                value: _saveToPrivate,
                                onChanged: (val) =>
                                    setState(() => _saveToPrivate = val),
                                secondary: Icon(
                                  _saveToPrivate
                                      ? Icons.lock_rounded
                                      : Icons.lock_open_rounded,
                                  color: _saveToPrivate
                                      ? AppTheme.accentGold
                                      : null,
                                ),
                                title: const Text(
                                  'Save to Private Folder',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  vault.isPinConfigured
                                      ? 'Protected by your 4-digit Vault PIN'
                                      : 'Set a 4-digit PIN in Private Folder to lock',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ),
                          ],
                        ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryRed,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: selectedOption == null
                        ? null
                        : () => _startDownload(selectedOption),
                    icon: const Icon(Icons.download_rounded),
                    label: Text(
                      selectedOption == null
                          ? 'Select a Format'
                          : 'Download ${selectedOption.label}'
                              '${selectedOption.sizeBytes != null ? ' (${FormatUtils.formatBytes(selectedOption.sizeBytes)})' : ''}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _sectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Color accentColor,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: accentColor),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
      ],
    );
  }

  Widget _buildFormatGrid(List<MediaFormatOption> options) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: options.map((opt) {
        final selected = opt.id == _selectedFormatId;
        final accent = opt.isAudio ? AppTheme.accentGold : AppTheme.primaryRed;
        return InkWell(
          onTap: () => setState(() => _selectedFormatId = opt.id),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 162,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selected
                  ? accent.withValues(alpha: 0.14)
                  : theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? accent
                    : theme.dividerColor.withValues(alpha: 0.16),
                width: selected ? 1.8 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (opt.qualityBadge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          opt.qualityBadge!,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: opt.isAudio ? Colors.black : Colors.white,
                          ),
                        ),
                      ),
                    const Spacer(),
                    Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 18,
                      color: selected ? accent : theme.hintColor,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  opt.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  opt.sizeBytes != null
                      ? FormatUtils.formatBytes(opt.sizeBytes)
                      : opt.container.toUpperCase(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color
                        ?.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Future<void> _startDownload(MediaFormatOption option) async {
    final manager = context.read<DownloadManagerService>();
    await manager.enqueueDownload(
      item: _resolvedItem,
      format: option,
      isPrivate: _saveToPrivate,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onDownloadStarted?.call();
  }
}
