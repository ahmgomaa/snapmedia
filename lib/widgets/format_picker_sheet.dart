import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/format_choices.dart';
import '../models/media_item.dart';
import '../services/download_manager_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'media_thumbnail.dart';

/// Pick what to download: one row per resolution, one button at the bottom.
///
/// Only resolutions that will produce a file with sound are listed. A site
/// reports the same height several times (per container, and once per stream);
/// those collapse into one row that carries the container toggle, so the list
/// reads as choices rather than as raw formats.
class FormatPickerSheet extends StatefulWidget {
  const FormatPickerSheet({
    super.key,
    required this.item,
    this.onDownloadStarted,
    this.onMuxedDownload,
  });

  final MediaItem item;
  final VoidCallback? onDownloadStarted;

  /// Downloads a video stream and an audio stream as one file. Supplied only
  /// when the engine can join them; until then a resolution that exists as two
  /// streams is not offered at all.
  final Future<void> Function(
    MediaFormatOption video,
    MediaFormatOption audio,
  )? onMuxedDownload;

  static Future<void> show(
    BuildContext context, {
    required MediaItem item,
    VoidCallback? onDownloadStarted,
    Future<void> Function(
      MediaFormatOption video,
      MediaFormatOption audio,
    )? onMuxedDownload,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => FormatPickerSheet(
        item: item,
        onDownloadStarted: onDownloadStarted,
        onMuxedDownload: onMuxedDownload,
      ),
    );
  }

  @override
  State<FormatPickerSheet> createState() => _FormatPickerSheetState();
}

class _FormatPickerSheetState extends State<FormatPickerSheet> {
  late MediaItem _resolvedItem;
  late FormatChoices _choices;

  /// What the bottom button will download.
  FormatPick? _selected;

  /// Container chosen per resolution, so a row keeps its toggle when another
  /// row is selected.
  final Map<int, String> _containerByHeight = {};

  @override
  void initState() {
    super.initState();
    _resolvedItem = widget.item;
    _choices = FormatChoices.from(
      _resolvedItem.formats,
      canMux: widget.onMuxedDownload != null,
    );
    _selected = _choices.recommended;
    final choice = _selected?.choice;
    if (choice != null) {
      _containerByHeight[choice.height] = _selected!.stream.container;
    }
  }

  FormatPick _pickFor(FormatChoice choice) =>
      FormatPick(choice, choice.streamIn(_containerByHeight[choice.height]));

  bool _isSelected(FormatPick? pick) {
    if (pick == null || _selected == null) return false;
    if (pick.choice == null || _selected!.choice == null) {
      return pick.stream.id == _selected!.stream.id;
    }
    return pick.choice!.height == _selected!.choice!.height;
  }

  void _selectChoice(FormatChoice choice) {
    setState(() => _selected = _pickFor(choice));
  }

  void _selectStream(MediaFormatOption option) {
    setState(() => _selected = FormatPick(null, option));
  }

  void _chooseContainer(FormatChoice choice, String container) {
    setState(() {
      _containerByHeight[choice.height] = container;
      _selected = _pickFor(choice);
    });
  }

  Future<void> _startDownload(FormatPick pick) async {
    final choice = pick.choice;
    final muxed = widget.onMuxedDownload;
    if (choice != null && choice.isPair && muxed != null) {
      await muxed(pick.stream, choice.audioForPair!);
    } else {
      final manager = context.read<DownloadManagerService>();
      await manager.enqueueDownload(
        item: _resolvedItem,
        format: pick.stream,
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onDownloadStarted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = _selected;

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: AppTheme.space8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(AppTheme.radiusPill),
              ),
            ),
            _header(theme),
            const Divider(height: 1),
            Expanded(
              child: _choices.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(AppTheme.space24),
                        child: Text(
                          'No downloadable video, audio or photo file was found for this item.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.space16,
                        AppTheme.space12,
                        AppTheme.space16,
                        AppTheme.space16,
                      ),
                      children: [
                        if (_choices.video.isNotEmpty) ...[
                          _sectionLabel(theme, 'Video', Icons.videocam_rounded),
                          const SizedBox(height: AppTheme.space8),
                          for (final choice in _choices.video)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppTheme.space8,
                              ),
                              child: _VideoRow(
                                choice: choice,
                                pick: _pickFor(choice),
                                selected: _isSelected(_pickFor(choice)),
                                recommended: _choices.recommended?.choice
                                        ?.height ==
                                    choice.height,
                                onSelect: () => _selectChoice(choice),
                                onContainer: (name) =>
                                    _chooseContainer(choice, name),
                              ),
                            ),
                          const SizedBox(height: AppTheme.space8),
                        ],
                        if (_choices.audio.isNotEmpty) ...[
                          _sectionLabel(
                            theme,
                            'Audio only',
                            Icons.headphones_rounded,
                          ),
                          const SizedBox(height: AppTheme.space8),
                          for (final option in _choices.audio)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppTheme.space8,
                              ),
                              child: _OptionRow(
                                option: option,
                                selected: _isSelected(FormatPick(null, option)),
                                onSelect: () => _selectStream(option),
                              ),
                            ),
                          const SizedBox(height: AppTheme.space8),
                        ],
                        if (_choices.photos.isNotEmpty) ...[
                          _sectionLabel(theme, 'Photos', Icons.image_rounded),
                          const SizedBox(height: AppTheme.space8),
                          for (final option in _choices.photos)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppTheme.space8,
                              ),
                              child: _OptionRow(
                                option: option,
                                selected: _isSelected(FormatPick(null, option)),
                                onSelect: () => _selectStream(option),
                                icon: Icons.photo_rounded,
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.space16,
                  AppTheme.space8,
                  AppTheme.space16,
                  AppTheme.space12,
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: AppTheme.minTouchTarget,
                  child: FilledButton.icon(
                    key: const Key('format_picker_download'),
                    style: FilledButton.styleFrom(
                      // The deeper red: white on the bright accent is 3.55:1.
                      backgroundColor: AppTheme.primaryRedDeep,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      ),
                    ),
                    onPressed:
                        selected == null ? null : () => _startDownload(selected),
                    icon: const Icon(Icons.download_rounded),
                    label: Text(
                      selected == null
                          ? 'Select a format'
                          : 'Download ${_describe(selected)}',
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

  /// "720p MP4 · 24.1 MB" for the bottom button.
  String _describe(FormatPick pick) {
    final option = pick.stream;
    final String head;
    if (option.height > 0) {
      head = '${option.height}p ${option.container.toUpperCase()}';
    } else if (option.isAudio) {
      final quality = option.qualityBadge;
      head = '${quality != null && quality.isNotEmpty ? quality : 'audio'} '
          '${option.container.toUpperCase()}';
    } else if (option.isImage) {
      head = 'photo ${option.container.toUpperCase()}';
    } else {
      head = option.container.toUpperCase();
    }
    final size = pick.sizeBytes;
    if (size != null && size > 0) {
      return '$head · ${FormatUtils.formatBytes(size)}';
    }
    return head;
  }

  Widget _header(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.space16,
        AppTheme.space12,
        AppTheme.space16,
        AppTheme.space12,
      ),
      child: Row(
        children: [
          MediaThumbnail(
            thumbnailUrl: _resolvedItem.thumbnailUrl,
            isAudio: _resolvedItem.isAudioOnly,
            width: 84,
            height: 52,
            borderRadius: AppTheme.radiusSm,
          ),
          const SizedBox(width: AppTheme.space12),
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
                const SizedBox(height: AppTheme.space4),
                Text(
                  _resolvedItem.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(ThemeData theme, String text, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppTheme.primaryRed),
        const SizedBox(width: AppTheme.space8),
        Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }
}

/// One resolution: label, size of the finished file, container toggle.
class _VideoRow extends StatelessWidget {
  const _VideoRow({
    required this.choice,
    required this.pick,
    required this.selected,
    required this.recommended,
    required this.onSelect,
    required this.onContainer,
  });

  final FormatChoice choice;
  final FormatPick pick;
  final bool selected;
  final bool recommended;
  final VoidCallback onSelect;
  final ValueChanged<String> onContainer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = pick.sizeBytes;

    return Semantics(
      button: true,
      selected: selected,
      label: choice.label,
      child: InkWell(
        key: Key('format_row_${choice.height}'),
        onTap: onSelect,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.space12,
            vertical: AppTheme.space12,
          ),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.primaryRed.withValues(alpha: 0.10)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(
              color: selected
                  ? AppTheme.primaryRed
                  : theme.dividerColor.withValues(alpha: 0.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            choice.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (recommended) ...[
                          const SizedBox(width: AppTheme.space8),
                          const _Badge(
                            text: 'Recommended',
                            color: AppTheme.successGreen,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTheme.space8),
                  Text(
                    size != null && size > 0
                        ? FormatUtils.formatBytes(size)
                        : '',
                    maxLines: 1,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
              if (choice.hasContainers) ...[
                const SizedBox(height: AppTheme.space8),
                Row(
                  children: [
                    for (final container in choice.containers)
                      Padding(
                        padding: const EdgeInsets.only(right: AppTheme.space8),
                        child: _Toggle(
                          key: Key(
                            'format_container_${choice.height}_$container',
                          ),
                          text: container.toUpperCase(),
                          selected: container == pick.stream.container,
                          onTap: () => onContainer(container),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// An audio or photo choice: one line, no container toggle.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.selected,
    required this.onSelect,
    this.icon = Icons.audiotrack_rounded,
  });

  final MediaFormatOption option;
  final bool selected;
  final VoidCallback onSelect;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = option.sizeBytes;
    return InkWell(
      key: Key('format_option_${option.id}'),
      onTap: onSelect,
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.space12,
          vertical: AppTheme.space12,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryRed.withValues(alpha: 0.10)
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(
            color: selected
                ? AppTheme.primaryRed
                : theme.dividerColor.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppTheme.accentGold),
            const SizedBox(width: AppTheme.space8),
            Expanded(
              child: Text(
                option.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (size != null && size > 0)
              Text(
                FormatUtils.formatBytes(size),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            if (selected) ...[
              const SizedBox(width: AppTheme.space8),
              const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: AppTheme.primaryRed,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    super.key,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusPill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.onSurface.withValues(alpha: 0.10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusPill),
          border: Border.all(
            color: selected
                ? theme.colorScheme.onSurface.withValues(alpha: 0.35)
                : theme.dividerColor.withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          text,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: selected
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
