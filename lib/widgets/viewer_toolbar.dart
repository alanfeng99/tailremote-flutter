import 'package:material_ui/material_ui.dart';

import '../models/host_status.dart';
import '../models/stream_prefs.dart';

/// Floating glassmorphic top toolbar mirroring TailRemote's `#toolbar`.
class ViewerToolbar extends StatelessWidget {
  const ViewerToolbar({
    super.key,
    required this.hostName,
    required this.activeDisplay,
    required this.prefs,
    required this.touchControlsVisible,
    required this.onTogglePin,
    required this.onOpenDisplayPanel,
    required this.onOpenStreamPanel,
    required this.onToggleSound,
    required this.onOpenTransferPanel,
    required this.onToggleTouchControls,
    required this.onDisconnect,
  });

  final String hostName;
  final DisplayInfo? activeDisplay;
  final StreamPrefs prefs;
  final bool touchControlsVisible;
  final VoidCallback onTogglePin;
  final VoidCallback onOpenDisplayPanel;
  final VoidCallback onOpenStreamPanel;
  final VoidCallback onToggleSound;
  final VoidCallback onOpenTransferPanel;
  final VoidCallback onToggleTouchControls;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 780),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xE6141418),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ToolbarButton(
              icon: prefs.toolbarPinned
                  ? Icons.push_pin_rounded
                  : Icons.push_pin_outlined,
              tooltip: prefs.toolbarPinned ? 'Unpin toolbar' : 'Pin toolbar',
              active: prefs.toolbarPinned,
              onPressed: onTogglePin,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: Icons.monitor_rounded,
              label: activeDisplay?.name ?? 'Display',
              tooltip: 'Display & resolution',
              onPressed: onOpenDisplayPanel,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: Icons.tune_rounded,
              label: prefs.modeLabel,
              tooltip: 'Stream mode & diagnostics',
              onPressed: onOpenStreamPanel,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: prefs.audio ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              label: 'Sound',
              active: prefs.audio,
              tooltip: prefs.audio ? 'Mute audio' : 'Unmute audio',
              onPressed: onToggleSound,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: Icons.swap_vert_circle_outlined,
              label: 'Files',
              tooltip: 'Clipboard & file transfers',
              onPressed: onOpenTransferPanel,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: Icons.touch_app_rounded,
              label: 'Touch',
              active: touchControlsVisible,
              tooltip: 'Toggle touch mouse & key bar',
              onPressed: onToggleTouchControls,
            ),
            Container(
              width: 1,
              height: 20,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: Colors.white.withValues(alpha: 0.14),
            ),
            _ToolbarButton(
              icon: Icons.close_rounded,
              label: 'Leave',
              tooltip: 'Disconnect from $hostName',
              destructive: true,
              onPressed: onDisconnect,
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.icon,
    this.label,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.destructive = false,
  });

  final IconData icon;
  final String? label;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final fg = destructive
        ? const Color(0xFFFCA5A5)
        : active
            ? const Color(0xFF93C5FD)
            : const Color(0xFFE4E4E7);

    final bg = active
        ? const Color(0x3360A5FA)
        : Colors.transparent;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: label == null ? 9 : 11,
              vertical: 8,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: fg),
                if (label != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    label!,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
