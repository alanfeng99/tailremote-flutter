import 'package:material_ui/material_ui.dart';

import '../state/session_controller.dart';
import '../theme/app_theme.dart';

/// Display switcher, HiDPI Retina scaling, Match my screen, and Virtual Display controls.
class DisplayPanelSheet extends StatefulWidget {
  const DisplayPanelSheet({super.key, required this.controller});

  final SessionController controller;

  @override
  State<DisplayPanelSheet> createState() => _DisplayPanelSheetState();
}

class _DisplayPanelSheetState extends State<DisplayPanelSheet> {
  bool _hidpi = true;

  @override
  void initState() {
    super.initState();
    final active = widget.controller.activeDisplay;
    if (active != null) {
      _hidpi = active.scaleFactor >= 1.5;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final displays = widget.controller.hostStatus?.displays ?? const [];
        final active = widget.controller.activeDisplay;
        final supportsVirtual = widget.controller.hostStatus?.virtualDisplays ?? true;
        final viewportSize = MediaQuery.sizeOf(context);

        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Displays & Resolution',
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
                for (final display in displays) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: display.id == active?.id
                          ? scheme.primary.withValues(alpha: 0.12)
                          : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: display.id == active?.id
                            ? scheme.primary
                            : scheme.outline,
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      leading: Icon(
                        display.isVirtual
                            ? Icons.desktop_access_disabled_rounded
                            : Icons.monitor_rounded,
                        color: display.id == active?.id ? scheme.primary : null,
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              display.name,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (display.hdr) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.warning.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'HDR10',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.warning,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      subtitle: Text(display.metaLabel),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (display.isVirtual)
                            IconButton(
                              tooltip: 'Remove virtual display',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              color: AppTheme.danger,
                              onPressed: () => widget.controller.removeVirtualDisplay(display),
                            ),
                          if (display.id == active?.id)
                            Icon(Icons.check_circle_rounded, color: scheme.primary, size: 20),
                        ],
                      ),
                      onTap: () {
                        widget.controller.selectDisplay(display);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      'Retina scaling',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('1×')),
                        ButtonSegment(value: true, label: Text('2× HiDPI')),
                      ],
                      selected: {_hidpi},
                      onSelectionChanged: (set) => setState(() => _hidpi = set.first),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await widget.controller.matchViewerResolution(
                            width: viewportSize.width.round(),
                            height: viewportSize.height.round(),
                            hidpi: _hidpi,
                          );
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.fit_screen_rounded, size: 18),
                        label: const Text('Match my screen'),
                      ),
                    ),
                    if (supportsVirtual) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            await widget.controller.createVirtualDisplay(
                              width: 1920,
                              height: 1080,
                              hidpi: _hidpi,
                            );
                            if (context.mounted) Navigator.of(context).pop();
                          },
                          icon: const Icon(Icons.add_to_queue_rounded, size: 18),
                          label: const Text('Virtual Display'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
