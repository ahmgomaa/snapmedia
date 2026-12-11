import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/download_task.dart';
import '../services/download_manager_service.dart';
import '../services/vault_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'media_thumbnail.dart';

class PrivateVaultView extends StatefulWidget {
  const PrivateVaultView({
    super.key,
    required this.onPlayTask,
  });

  final void Function(DownloadTask task, List<DownloadTask> playlist) onPlayTask;

  @override
  State<PrivateVaultView> createState() => _PrivateVaultViewState();
}

class _PrivateVaultViewState extends State<PrivateVaultView> {
  String _pinBuffer = '';
  String? _firstSetupPin;
  String? _errorText;
  final TextEditingController _recoveryController = TextEditingController();

  @override
  void dispose() {
    _recoveryController.dispose();
    super.dispose();
  }

  void _onDigitPressed(String digit, VaultService vault) {
    if (_pinBuffer.length >= 4) return;
    setState(() {
      _errorText = null;
      _pinBuffer += digit;
    });
    if (_pinBuffer.length == 4) {
      _submitPin(vault);
    }
  }

  void _onBackspace() {
    if (_pinBuffer.isEmpty) return;
    setState(() {
      _errorText = null;
      _pinBuffer = _pinBuffer.substring(0, _pinBuffer.length - 1);
    });
  }

  Future<void> _submitPin(VaultService vault) async {
    final entered = _pinBuffer;
    if (!vault.isPinConfigured) {
      if (_firstSetupPin == null) {
        setState(() {
          _firstSetupPin = entered;
          _pinBuffer = '';
          _errorText = null;
        });
      } else if (_firstSetupPin == entered) {
        await vault.setupPin(
          entered,
          recoveryAnswer: _recoveryController.text,
        );
        if (!mounted) return;
        setState(() {
          _firstSetupPin = null;
          _pinBuffer = '';
          _errorText = null;
        });
      } else {
        setState(() {
          _firstSetupPin = null;
          _pinBuffer = '';
          _errorText = 'PINs did not match. Try creating your 4-digit PIN again.';
        });
      }
      return;
    }

    final ok = vault.verifyAndUnlock(entered);
    if (!ok) {
      setState(() {
        _pinBuffer = '';
        _errorText = 'Incorrect PIN. Please try again.';
      });
    } else {
      setState(() {
        _pinBuffer = '';
        _errorText = null;
      });
    }
  }

  Future<void> _showRecoveryDialog(VaultService vault) async {
    final answerCtrl = TextEditingController();
    final newPinCtrl = TextEditingController();
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Reset Vault PIN'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Enter your recovery word (favorite city or pet) and a new 4-digit PIN.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: answerCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Recovery word',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: newPinCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'New 4-digit PIN',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (dialogError != null)
                    Text(
                      dialogError!,
                      style: const TextStyle(color: AppTheme.primaryRed),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final ok = await vault.resetWithRecovery(
                      answerCtrl.text,
                      newPinCtrl.text,
                    );
                    if (!ctx.mounted) return;
                    if (ok) {
                      Navigator.of(ctx).pop();
                    } else {
                      setDialogState(() {
                        dialogError =
                            'Recovery word mismatch or invalid 4-digit PIN.';
                      });
                    }
                  },
                  child: const Text('Reset PIN'),
                ),
              ],
            );
          },
        );
      },
    );
    answerCtrl.dispose();
    newPinCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultService>();
    final downloads = context.watch<DownloadManagerService>();
    final privateTasks = downloads.privateCompletedTasks;

    if (!vault.isPinConfigured) {
      return _buildPinPadView(
        context,
        vault: vault,
        title: _firstSetupPin == null
            ? 'Set Private Folder PIN'
            : 'Confirm Your 4-Digit PIN',
        subtitle: _firstSetupPin == null
            ? 'Protect private downloads behind a 4-digit PIN & .nomedia vault'
            : 'Re-enter your 4-digit PIN to confirm',
        showRecoverySetup: _firstSetupPin == null,
      );
    }

    if (!vault.isUnlocked) {
      return _buildPinPadView(
        context,
        vault: vault,
        title: 'Private Folder Locked',
        subtitle:
            'Enter your 4-digit PIN to view ${privateTasks.length} hidden file(s)',
        showForgotLink: vault.hasRecoveryQuestion,
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              const Icon(Icons.lock_open_rounded,
                  color: AppTheme.accentGold, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Private Vault Unlocked (${privateTasks.length})',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: vault.lock,
                icon: const Icon(Icons.lock_rounded, size: 16),
                label: const Text('Lock'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: privateTasks.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.folder_special_rounded,
                            size: 56, color: AppTheme.accentGold),
                        SizedBox(height: 12),
                        Text(
                          'Private Folder is empty',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Toggle "Save to Private Folder" when downloading, or move existing files here from the Downloaded tab.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: privateTasks.length,
                  itemBuilder: (context, index) {
                    final task = privateTasks[index];
                    return ListTile(
                      leading: MediaThumbnail(
                        thumbnailUrl: task.thumbnailUrl,
                        isAudio: task.isAudio,
                        width: 64,
                        height: 44,
                        borderRadius: 8,
                      ),
                      title: Text(
                        task.mediaTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${task.formatLabel} • ${FormatUtils.formatBytes(task.totalBytes)}',
                      ),
                      onTap: () => widget.onPlayTask(task, privateTasks),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) async {
                          if (action == 'play') {
                            widget.onPlayTask(task, privateTasks);
                          } else if (action == 'unhide') {
                            await downloads.moveTaskPrivacy(task.id, false);
                          } else if (action == 'delete') {
                            await downloads.cancelAndDeleteTask(task.id);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'play', child: Text('Play')),
                          PopupMenuItem(
                            value: 'unhide',
                            child: Text('Move to Public Downloads'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete permanently'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildPinPadView(
    BuildContext context, {
    required VaultService vault,
    required String title,
    required String subtitle,
    bool showRecoverySetup = false,
    bool showForgotLink = false,
  }) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: AppTheme.accentGold.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.lock_rounded,
              size: 30,
              color: AppTheme.accentGold,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(4, (i) {
              final filled = i < _pinBuffer.length;
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 8),
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: filled
                      ? AppTheme.primaryRed
                      : theme.dividerColor.withValues(alpha: 0.25),
                ),
              );
            }),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorText!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.primaryRed,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (showRecoverySetup) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: 280,
              child: TextField(
                controller: _recoveryController,
                decoration: const InputDecoration(
                  labelText: 'Optional recovery word (city or pet)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: 260,
            child: Column(
              children: [
                for (final row in [
                  ['1', '2', '3'],
                  ['4', '5', '6'],
                  ['7', '8', '9'],
                  ['', '0', 'back'],
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: row.map((key) {
                        if (key.isEmpty) {
                          return const SizedBox(width: 64, height: 64);
                        }
                        if (key == 'back') {
                          return SizedBox(
                            width: 64,
                            height: 64,
                            child: IconButton(
                              onPressed: _onBackspace,
                              icon: const Icon(Icons.backspace_outlined),
                            ),
                          );
                        }
                        return SizedBox(
                          width: 64,
                          height: 64,
                          child: OutlinedButton(
                            key: Key('pin_digit_$key'),
                            style: OutlinedButton.styleFrom(
                              shape: const CircleBorder(),
                            ),
                            onPressed: () => _onDigitPressed(key, vault),
                            child: Text(
                              key,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          ),
          if (showForgotLink) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _showRecoveryDialog(vault),
              child: const Text('Forgot PIN? Reset with recovery word'),
            ),
          ],
        ],
      ),
    );
  }
}
