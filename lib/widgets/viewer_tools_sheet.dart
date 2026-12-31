import 'package:material_ui/material_ui.dart';

import '../models/stream_prefs.dart';
import '../state/session_controller.dart';

/// Spacious, calm quick-controls bottom sheet opened from the Viewer top bar.
/// Houses touch mode, drag lock, zoom/orientation, audio, and entry points
/// to Displays, Stream/FPS/Diagnostics, and Clipboard & Files.
class ViewerToolsSheet extends StatelessWidget {
  const ViewerToolsSheet({
    super.key,
    required this.controller,
    required this.dragLocked,
    required this.isZoomed,
    required this.isLandscapeLocked,
    required this.onToggleDragLock,
    required this.onToggleZoom,
    required this.onToggleOrientation,
    required this.onOpenDisplayPanel,
    required this.onOpenStreamPanel,
    required this.onOpenTransferPanel,
  });

  final SessionController controller;
  final bool dragLocked;
  final bool isZoomed;
  final bool isLandscapeLocked;
  final VoidCallback onToggleDragLock;
  final VoidCallback onToggleZoom;
  final VoidCallback onToggleOrientation;
  final VoidCallback onOpenDisplayPanel;
  final VoidCallback onOpenStreamPanel;
  final VoidCallback onOpenTransferPanel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final prefs = controller.prefs;
        final display = controller.activeDisplay;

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
                      'Viewer Controls',
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Input mode
                Row(
                  children: [
                    Text(
                      'Touch Mode',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    SegmentedButton<TouchInputMode>(
                      segments: const [
                        ButtonSegment(
                          value: TouchInputMode.trackpad,
                          label: Text('Trackpad'),
                          icon: Icon(Icons.mouse_outlined, size: 16),
                        ),
                        ButtonSegment(
                          value: TouchInputMode.direct,
                          label: Text('Direct'),
                          icon: Icon(Icons.touch_app_rounded, size: 16),
                        ),
                      ],
                      selected: {prefs.touchMode},
                      onSelectionChanged: (set) =>
                          controller.setTouchMode(set.first),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Quick action tiles
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _QuickTile(
                      icon: Icons.search_rounded,
                      label: prefs.magnifierEnabled ? 'Loupe ON' : 'Loupe OFF',
                      active: prefs.magnifierEnabled,
                      onTap: () => controller
                          .setMagnifierEnabled(!prefs.magnifierEnabled),
                    ),
                    _QuickTile(
                      icon: Icons.my_location_rounded,
                      label: 'Find Cursor',
                      onTap: () {
                        controller.locateCursor();
                        Navigator.of(context).pop();
                      },
                    ),
                    _QuickTile(
                      icon: dragLocked
                          ? Icons.pan_tool_rounded
                          : Icons.pan_tool_outlined,
                      label: dragLocked ? 'Drag ON' : 'Drag Hold',
                      active: dragLocked,
                      onTap: () {
                        onToggleDragLock();
                        Navigator.of(context).pop();
                      },
                    ),
                    _QuickTile(
                      icon: isZoomed
                          ? Icons.fit_screen_rounded
                          : Icons.zoom_in_rounded,
                      label: isZoomed ? 'Fit Screen' : 'Zoom 2×',
                      active: isZoomed,
                      onTap: () {
                        onToggleZoom();
                        Navigator.of(context).pop();
                      },
                    ),
                    _QuickTile(
                      icon: Icons.screen_rotation_rounded,
                      label: isLandscapeLocked ? 'Unlock Rot.' : 'Landscape',
                      active: isLandscapeLocked,
                      onTap: () {
                        onToggleOrientation();
                        Navigator.of(context).pop();
                      },
                    ),
                    _QuickTile(
                      icon: prefs.audio
                          ? Icons.volume_up_rounded
                          : Icons.volume_off_rounded,
                      label: prefs.audio ? 'Sound ON' : 'Muted',
                      active: prefs.audio,
                      onTap: controller.toggleAudio,
                    ),
                  ],
                ),

                const SizedBox(height: 18),
                Row(
                  children: [
                    Text(
                      'Cursor Size',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    SegmentedButton<CursorSize>(
                      segments: const [
                        ButtonSegment(value: CursorSize.normal, label: Text('1×')),
                        ButtonSegment(value: CursorSize.large, label: Text('1.4×')),
                        ButtonSegment(value: CursorSize.extraLarge, label: Text('1.8×')),
                      ],
                      selected: {prefs.cursorSize},
                      onSelectionChanged: (set) =>
                          controller.setCursorSize(set.first),
                    ),
                  ],
                ),

                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 8),

                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.monitor_rounded, color: scheme.primary),
                  title: const Text('Display & Resolution'),
                  subtitle: Text(display?.metaLabel ?? 'Manage host displays'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).pop();
                    onOpenDisplayPanel();
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.tune_rounded, color: scheme.primary),
                  title: const Text('Stream Quality & Diagnostics'),
                  subtitle: Text(
                    '${prefs.modeLabel} · ${prefs.codec.label}${prefs.showHud ? " · HUD ON" : ""}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).pop();
                    onOpenStreamPanel();
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.swap_vert_circle_outlined,
                    color: scheme.primary,
                  ),
                  title: const Text('Clipboard & File Transfers'),
                  subtitle: const Text('Sync text or upload files directly to host'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).pop();
                    onOpenTransferPanel();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: active
          ? scheme.primary.withValues(alpha: 0.16)
          : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? scheme.primary : scheme.outline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: active ? scheme.primary : scheme.onSurface,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: active ? scheme.primary : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
