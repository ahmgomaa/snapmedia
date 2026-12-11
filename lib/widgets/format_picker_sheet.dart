import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../l10n/l10n.dart';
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
///
/// The same widget is shown from Home and Link and, through the share target,
/// from a link shared by another app, so the choice looks and behaves the same
/// wherever it is made.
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
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0xB3000000),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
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
    final l10n = context.l10n;
    final selected = _selected;
    assert(l10n.chooseQuality.isNotEmpty);

    // Sized to its content, capped at most of the screen, so a short list does
    // not leave a sheet full of empty space below the last row.
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: Builder(
        builder: (context) {
        return DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(28),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
              const SizedBox(height: AppTheme.space8),
              _hero(theme),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.space16,
                  AppTheme.space12,
                  AppTheme.space16,
                  AppTheme.space8,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l10n.chooseQuality,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.65,
                      ),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: _choices.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppTheme.space24),
                          child: Text(
                            l10n.noStreamsFound,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(
                          AppTheme.space16,
                          0,
                          AppTheme.space16,
                          AppTheme.space12,
                        ),
                        children: [
                          for (final choice in _choices.video)
                            _VideoRow(
                              choice: choice,
                              pick: _pickFor(choice),
                              selected: _isSelected(_pickFor(choice)),
                              recommended:
                                  _choices.recommended?.choice?.height ==
                                      choice.height,
                              onSelect: () => _selectChoice(choice),
                              onContainer: (name) =>
                                  _chooseContainer(choice, name),
                            ),
                          for (final option in _choices.audio)
                            _OptionRow(
                              option: option,
                              selected: _isSelected(FormatPick(null, option)),
                              onSelect: () => _selectStream(option),
                            ),
                          for (final option in _choices.photos)
                            _OptionRow(
                              option: option,
                              selected: _isSelected(FormatPick(null, option)),
                              onSelect: () => _selectStream(option),
                              isPhoto: true,
                            ),
                        ],
                      ),
              ),
              _footer(theme, l10n, selected),
            ],
          ),
        );
        },
      ),
    );
  }

  /// The still, with the title set over it: one glance says what is being
  /// downloaded before the rows say at what quality.
  Widget _hero(ThemeData theme) {
    final duration = _resolvedItem.durationSeconds ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.space16,
        AppTheme.space4,
        AppTheme.space16,
        0,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = (width * 9 / 16).clamp(88.0, 112.0);
          return SizedBox(
            height: height,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MediaThumbnail(
                    thumbnailUrl: _resolvedItem.thumbnailUrl,
                    isAudio: _resolvedItem.isAudioOnly,
                    width: width,
                    height: height,
                    borderRadius: 0,
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0xE6000000)],
                      ),
                    ),
                  ),
                  if (duration > 0)
                    PositionedDirectional(
                      top: AppTheme.space8,
                      end: AppTheme.space8,
                      child: _Pill(
                        text: _clock(duration),
                        background: const Color(0xB3000000),
                        color: Colors.white,
                      ),
                    ),
                  PositionedDirectional(
                    start: AppTheme.space12,
                    end: AppTheme.space12,
                    bottom: AppTheme.space12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _resolvedItem.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: AppTheme.space4),
                        _Pill(
                          text: _resolvedItem.author.trim().isEmpty
                              ? _resolvedItem.sourceName
                              : '${_resolvedItem.author}  ·  '
                                  '${_resolvedItem.sourceName}',
                          background: const Color(0x33FFFFFF),
                          color: const Color(0xFFE7E9EE),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _footer(ThemeData theme, AppLocalizations l10n, FormatPick? pick) {
    final size = pick?.sizeBytes;
    final approximate = pick?.sizeApproximate ?? false;
    final head = pick == null ? '' : _describe(pick);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.space16,
          AppTheme.space4,
          AppTheme.space16,
          AppTheme.space12,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    size != null && size > 0
                        ? FormatUtils.formatBytes(size, approximate: approximate)
                        : l10n.selectFormat,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (pick != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      head,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppTheme.space12),
            Semantics(
              button: true,
              label: pick == null
                  ? l10n.selectFormat
                  : l10n.downloadFormatNoSize(head),
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  key: const Key('format_picker_download'),
                  style: FilledButton.styleFrom(
                    // The deeper red: white on the bright accent is 3.55:1.
                    backgroundColor: AppTheme.primaryRedDeep,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: pick == null ? null : () => _startDownload(pick),
                  icon: const Icon(Icons.download_rounded, size: 20),
                  label: Text(
                    l10n.download,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "1080p MP4" for the line under the size.
  String _describe(FormatPick pick) {
    final option = pick.stream;
    if (option.height > 0) {
      return '${option.height}p ${option.container.toUpperCase()}';
    }
    if (option.isAudio) {
      final quality = option.qualityBadge;
      return '${quality != null && quality.isNotEmpty ? quality : 'audio'} '
          '${option.container.toUpperCase()}';
    }
    if (option.isImage) return 'photo ${option.container.toUpperCase()}';
    return option.container.toUpperCase();
  }

  static String _clock(int seconds) {
    final minutes = seconds ~/ 60;
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }
}

/// One resolution: a badge with the height, what the file will be, the size of
/// the finished file, and a container toggle when the site offers more than one.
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
    final l10n = context.l10n;
    final size = pick.sizeBytes;
    final approximate = pick.sizeApproximate;

    return Semantics(
      button: true,
      selected: selected,
      label: choice.label,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppTheme.space8),
        child: InkWell(
          key: Key('format_row_${choice.height}'),
          onTap: onSelect,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          child: _RowCard(
            selected: selected,
            child: Row(
              children: [
                _QualityBadge(
                  selected: selected,
                  child: Text(
                    '${choice.height}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: selected
                          ? AppTheme.primaryRed
                          : theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _qualityName(l10n, choice.height),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (recommended) ...[
                            const SizedBox(width: AppTheme.space8),
                            _Pill(
                              text: l10n.recommended,
                              background: AppTheme.accentGold.withValues(
                                alpha: 0.18,
                              ),
                              color: AppTheme.accentGold,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        choice.hasContainers
                            ? pick.stream.container.toUpperCase()
                            : '${pick.stream.container.toUpperCase()}  ·  '
                                '${l10n.withSound}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.6,
                          ),
                        ),
                      ),
                      if (choice.hasContainers) ...[
                        const SizedBox(height: AppTheme.space8),
                        Row(
                          children: [
                            for (final container in choice.containers)
                              Padding(
                                padding: const EdgeInsets.only(
                                  right: AppTheme.space8,
                                ),
                                child: _Toggle(
                                  key: Key(
                                    'format_container_${choice.height}'
                                    '_$container',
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
                const SizedBox(width: AppTheme.space8),
                Text(
                  size != null && size > 0
                      ? FormatUtils.formatBytes(size, approximate: approximate)
                      : '',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: AppTheme.space12),
                _Radio(selected: selected),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An audio or photo choice: the same row, with a gold note badge.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.selected,
    required this.onSelect,
    this.isPhoto = false,
  });

  final MediaFormatOption option;
  final bool selected;
  final VoidCallback onSelect;
  final bool isPhoto;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final size = option.sizeBytes;
    final approximate = option.sizeApproximate;
    final accent = isPhoto ? AppTheme.primaryRed : AppTheme.accentGold;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.space8),
      child: InkWell(
        key: Key('format_option_${option.id}'),
        onTap: onSelect,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        child: _RowCard(
          selected: selected,
          child: Row(
            children: [
              _QualityBadge(
                selected: selected,
                accent: accent,
                child: Icon(
                  isPhoto ? Icons.image_rounded : Icons.music_note_rounded,
                  size: 20,
                  color: accent,
                ),
              ),
              const SizedBox(width: AppTheme.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isPhoto ? l10n.photos : l10n.audioOnly,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _meta(option),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppTheme.space8),
              Text(
                size != null && size > 0
                    ? FormatUtils.formatBytes(size, approximate: approximate)
                    : '',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: AppTheme.space12),
              _Radio(selected: selected),
            ],
          ),
        ),
      ),
    );
  }

  String _meta(MediaFormatOption option) {
    final parts = <String>[
      option.container.toUpperCase(),
      if (option.qualityBadge != null && option.qualityBadge!.isNotEmpty)
        option.qualityBadge!,
    ];
    return parts.join('  ·  ');
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({required this.selected, required this.child});
  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.space12,
        vertical: AppTheme.space12,
      ),
      decoration: BoxDecoration(
        color: selected
            ? AppTheme.primaryRed.withValues(alpha: 0.10)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(
          color: selected
              ? AppTheme.primaryRed
              : theme.colorScheme.outline.withValues(alpha: 0.6),
          width: selected ? 1.5 : 1,
        ),
      ),
      child: child,
    );
  }
}

class _QualityBadge extends StatelessWidget {
  const _QualityBadge({
    required this.selected,
    required this.child,
    this.accent,
  });

  final bool selected;
  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ring = accent ??
        (selected ? AppTheme.primaryRed : theme.colorScheme.outline);
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.colorScheme.surface,
        border: Border.all(color: ring, width: 1.5),
      ),
      child: child,
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? AppTheme.primaryRed : theme.colorScheme.outline,
          width: selected ? 6 : 1.5,
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.background,
    required this.color,
  });

  final String text;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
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

/// "Full HD" for 1080, "HD" for 720, "SD" below, and the raw height otherwise.
String _qualityName(AppLocalizations l10n, int height) {
  if (height >= 2160) return l10n.qualityUltraHd;
  if (height >= 1080) return l10n.qualityFullHd;
  if (height >= 720) return l10n.qualityHd;
  if (height > 0) return l10n.qualitySd;
  return l10n.videoSection;
}
