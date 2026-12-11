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
/// A site reports the same resolution several times (per container, and once
/// per silent DASH stream). Those collapse into a single row that carries the
/// container toggle and hides the silent variant behind a secondary control,
/// so the list reads as choices rather than as raw formats.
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
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          FormatPickerSheet(item: item, onDownloadStarted: onDownloadStarted),
    );
  }

  @override
  State<FormatPickerSheet> createState() => _FormatPickerSheetState();
}

class _FormatPickerSheetState extends State<FormatPickerSheet> {
  late MediaItem _resolvedItem;
  late FormatChoices _choices;

  /// The option the bottom button will download.
  MediaFormatOption? _selected;

  /// Container chosen per resolution, so a row keeps its toggle when another
  /// row is selected.
  final Map<int, String> _containerByHeight = {};

  /// Resolutions where the user asked for the silent variant.
  final Set<int> _silentSelected = {};

  @override
  void initState() {
    super.initState();
    _resolvedItem = widget.item;
    _choices = FormatChoices.from(_resolvedItem.formats);
    _selected = _choices.recommended;
    final chosen = _selected;
    if (chosen != null && chosen.height > 0) {
      _containerByHeight[chosen.height] = chosen.container;
    }
  }

  FormatChoice? _choiceOf(MediaFormatOption? option) {
    if (option == null) return null;
    for (final choice in _choices.video) {
      if (choice.height == option.height) return choice;
    }
    return null;
  }

  /// The option a resolution row would download right now.
  MediaFormatOption _optionFor(FormatChoice choice) {
    final container = _containerByHeight[choice.height];
    final wantsSilent = _silentSelected.contains(choice.height);
    if (!choice.hasSound) {
      return choice.silentIn(container) ?? choice.silent.first;
    }
    if (wantsSilent) {
      return choice.silentIn(container) ??
          choice.withSoundIn(container) ??
          choice.preferred;
    }
    return choice.withSoundIn(container) ?? choice.preferred;
  }

  /// A row is silent when the user asked for it, or when the height simply has
  /// no muxed stream at all.
  bool _isSilent(FormatChoice choice) =>
      !choice.hasSound || _silentSelected.contains(choice.height);

  void _selectVideo(FormatChoice choice, {bool silent = false}) {
    setState(() {
      if (silent && choice.hasSound) {
        _silentSelected.add(choice.height);
      } else {
        _silentSelected.remove(choice.height);
      }
      final option = _optionFor(choice);
      _selected = option;
      _containerByHeight[choice.height] = option.container;
    });
  }

  void _chooseContainer(FormatChoice choice, String container) {
    setState(() {
      _containerByHeight[choice.height] = container;
      // Picking a container that only exists without sound switches the row to
      // it; picking one with sound switches back.
      if (choice.withSoundIn(container)?.container == container) {
        _silentSelected.remove(choice.height);
      } else {
        _silentSelected.add(choice.height);
      }
      _selected = _optionFor(choice);
    });
  }

  void _selectOption(MediaFormatOption option) {
    setState(() => _selected = option);
  }

  bool _isSelected(MediaFormatOption? option) =>
      option != null && _selected?.id == option.id;

  Future<void> _startDownload(MediaFormatOption option) async {
    final manager = context.read<DownloadManagerService>();
    await manager.enqueueDownload(item: _resolvedItem, format: option);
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
                                selected: _isSelected(_optionFor(choice)),
                                recommended:
                                    !_silentSelected.contains(choice.height) &&
                                    _choiceOf(_choices.recommended)?.height ==
                                        choice.height,
                                chosenContainer: _optionFor(choice).container,
                                silentSelected: _isSilent(choice),
                                // Only offered where there is a silent variant
                                // to switch to.
                                canToggleSound:
                                    choice.hasSound && choice.hasSilent,
                                onSelect: () => _selectVideo(choice),
                                onSelectSilent:
                                    choice.hasSound && choice.hasSilent
                                    ? () => _selectVideo(
                                        choice,
                                        silent: !_silentSelected.contains(
                                          choice.height,
                                        ),
                                      )
                                    : null,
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
                              child: _AudioRow(
                                option: option,
                                selected: _isSelected(option),
                                onSelect: () => _selectOption(option),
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
                              child: _AudioRow(
                                option: option,
                                selected: _isSelected(option),
                                onSelect: () => _selectOption(option),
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
                      backgroundColor: AppTheme.primaryRed,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      ),
                    ),
                    onPressed: selected == null
                        ? null
                        : () => _startDownload(selected),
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
  String _describe(MediaFormatOption option) {
    final String head;
    if (option.height > 0) {
      head = '${option.height}p ${option.container.toUpperCase()}';
    } else if (option.isAudio) {
      final quality = option.qualityBadge;
      head =
          '${quality != null && quality.isNotEmpty ? quality : 'audio'} '
          '${option.container.toUpperCase()}';
    } else if (option.isImage) {
      head = 'photo ${option.container.toUpperCase()}';
    } else {
      head = option.container.toUpperCase();
    }
    final size = option.sizeBytes;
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

/// One resolution: label, size, container toggle, and the silent variant.
class _VideoRow extends StatelessWidget {
  const _VideoRow({
    required this.choice,
    required this.selected,
    required this.recommended,
    required this.chosenContainer,
    required this.silentSelected,
    required this.canToggleSound,
    required this.onSelect,
    required this.onSelectSilent,
    required this.onContainer,
  });

  final FormatChoice choice;
  final bool selected;
  final bool recommended;
  final String chosenContainer;
  final bool silentSelected;

  /// False when the height has no muxed stream at all, so the note is a fact
  /// about the row rather than something the user can switch off.
  final bool canToggleSound;
  final VoidCallback onSelect;
  final VoidCallback? onSelectSilent;
  final ValueChanged<String> onContainer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final option =
        (silentSelected
            ? choice.silentIn(chosenContainer)
            : choice.withSoundIn(chosenContainer)) ??
        choice.preferred;

    return Semantics(
      button: true,
      selected: selected,
      label:
          '${choice.label} '
                  '${silentSelected ? 'video only, no sound' : ''}'
              .trim(),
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
                  Text(
                    choice.label,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (recommended) ...[
                    const SizedBox(width: AppTheme.space8),
                    _Badge(text: 'Recommended', color: AppTheme.successGreen),
                  ],
                  const Spacer(),
                  Text(
                    option.sizeBytes != null && option.sizeBytes! > 0
                        ? FormatUtils.formatBytes(option.sizeBytes)
                        : '',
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
                          selected: container == option.container,
                          onTap: () => onContainer(container),
                        ),
                      ),
                  ],
                ),
              ],
              if (canToggleSound || silentSelected) ...[
                const SizedBox(height: AppTheme.space8),
                InkWell(
                  key: Key('format_silent_${choice.height}'),
                  onTap: canToggleSound ? onSelectSilent : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(
                          !canToggleSound
                              ? Icons.info_outline_rounded
                              : silentSelected
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          size: 16,
                          color: silentSelected
                              ? AppTheme.primaryRed
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                        ),
                        const SizedBox(width: AppTheme.space8),
                        Text(
                          'video only, no sound',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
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
class _AudioRow extends StatelessWidget {
  const _AudioRow({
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
