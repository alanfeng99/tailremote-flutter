import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/transfer_item.dart';
import '../state/session_controller.dart';
import '../theme/app_theme.dart';

/// Bidirectional clipboard sync and P2P file transfer queue sheet.
class TransferPanelSheet extends StatefulWidget {
  const TransferPanelSheet({super.key, required this.controller});

  final SessionController controller;

  @override
  State<TransferPanelSheet> createState() => _TransferPanelSheetState();
}

class _TransferPanelSheetState extends State<TransferPanelSheet> {
  final _clipboardCtrl = TextEditingController();
  TransferDestination _destination = TransferDestination.downloads;

  @override
  void initState() {
    super.initState();
    _clipboardCtrl.text = widget.controller.remoteClipboard;
  }

  @override
  void dispose() {
    _clipboardCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final transfers = widget.controller.transfers;

        return Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            20,
            24,
            28 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Clipboard & Files',
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Remote Clipboard',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _clipboardCtrl,
                  maxLines: 3,
                  minLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Text synced with remote host clipboard…',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await widget.controller.pullClipboard();
                          _clipboardCtrl.text = widget.controller.remoteClipboard;
                          await Clipboard.setData(
                            ClipboardData(text: widget.controller.remoteClipboard),
                          );
                        },
                        icon: const Icon(Icons.download_rounded, size: 17),
                        label: const Text('Pull from Host'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => widget.controller.pushClipboard(_clipboardCtrl.text),
                        icon: const Icon(Icons.upload_rounded, size: 17),
                        label: const Text('Push to Host'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const Divider(),
                const SizedBox(height: 18),
                Text(
                  'Upload Destination',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                SegmentedButton<TransferDestination>(
                  segments: const [
                    ButtonSegment(
                      value: TransferDestination.downloads,
                      label: Text('Downloads'),
                    ),
                    ButtonSegment(
                      value: TransferDestination.desktop,
                      label: Text('Desktop'),
                    ),
                    ButtonSegment(
                      value: TransferDestination.clipboard,
                      label: Text('Clipboard'),
                    ),
                  ],
                  selected: {_destination},
                  onSelectionChanged: (set) => setState(() => _destination = set.first),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => widget.controller.sendQuickSampleFile(_destination),
                  icon: const Icon(Icons.note_add_outlined, size: 18),
                  label: Text('Send test file to ${_destination.label}'),
                ),
                const SizedBox(height: 18),
                if (transfers.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Text(
                      'No transfers yet. Uploads stream directly to the host via /api/files/upload with zero cloud relay.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  )
                else
                  for (final item in transfers)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: scheme.outline),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                item.direction == TransferDirection.upload
                                    ? Icons.upload_file_rounded
                                    : Icons.download_for_offline_outlined,
                                size: 18,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  item.name,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                TransferItem.formatBytes(item.totalBytes),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: item.progress,
                            minHeight: 5,
                            borderRadius: BorderRadius.circular(99),
                            color: item.status == TransferStatus.failed
                                ? AppTheme.danger
                                : item.status == TransferStatus.done
                                    ? AppTheme.success
                                    : scheme.primary,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${item.destination.label} · ${item.status.name}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}
