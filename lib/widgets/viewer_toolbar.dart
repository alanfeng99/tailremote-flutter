import 'package:material_ui/material_ui.dart';

import '../models/host_status.dart';
import '../models/stream_prefs.dart';

/// Collapsible floating translucent control pill for desktop & mobile viewers.
///
/// Collapses into a minimal non-intrusive top handle so it never blocks the
/// macOS menu bar, and expands smoothly on tap.
class ViewerToolbar extends StatelessWidget {
  const ViewerToolbar({
    super.key,
    required this.hostName,
    required this.activeDisplay,
    required this.prefs,
    required this.collapsed,
    required this.dragLocked,
    required this.isZoomed,
    required this.isLandscapeLocked,
    required this.touchControlsVisible,
    required this.onToggleCollapsed,
    required this.onToggleTouchMode,
    required this.onToggleDragLock,
    required this.onToggleZoom,
    required this.onToggleOrientation,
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
  final bool collapsed;
  final bool dragLocked;
  final bool isZoomed;
  final bool isLandscapeLocked;
  final bool touchControlsVisible;
  final VoidCallback onToggleCollapsed;
  final VoidCallback onToggleTouchMode;
  final VoidCallback onToggleDragLock;
  final VoidCallback onToggleZoom;
  final VoidCallback onToggleOrientation;
  final VoidCallback onOpenDisplayPanel;
  final VoidCallback onOpenStreamPanel;
  final VoidCallback onToggleSound;
  final VoidCallback onOpenTransferPanel;
  final VoidCallback onToggleTouchControls;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    if (collapsed) {
      return Material(
        color: const Color(0xCC141418),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onToggleCollapsed,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 24,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  prefs.touchMode.label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(maxWidth: 920),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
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
              icon: Icons.keyboard_arrow_up_rounded,
              tooltip: 'Hide control bar',
              onPressed: onToggleCollapsed,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: prefs.touchMode == TouchInputMode.trackpad
                  ? Icons.mouse_outlined
                  : Icons.touch_app_rounded,
              label: prefs.touchMode.label,
              active: true,
              tooltip: 'Switch Trackpad / Direct Touch mode',
              onPressed: onToggleTouchMode,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: dragLocked ? Icons.pan_tool_rounded : Icons.pan_tool_outlined,
              label: 'Drag',
              active: dragLocked,
              tooltip: 'Hold left mouse button for selecting text or dragging windows',
              onPressed: onToggleDragLock,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: Icons.keyboard_rounded,
              label: 'Keys',
              active: touchControlsVisible,
              tooltip: 'Toggle keyboard & modifier bar',
              onPressed: onToggleTouchControls,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: isZoomed ? Icons.fit_screen_rounded : Icons.zoom_in_rounded,
              label: isZoomed ? 'Fit' : '2×',
              active: isZoomed,
              tooltip: isZoomed ? 'Reset zoom to fit' : 'Zoom in 2×',
              onPressed: onToggleZoom,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: Icons.screen_rotation_rounded,
              active: isLandscapeLocked,
              tooltip: isLandscapeLocked ? 'Unlock orientation' : 'Lock landscape',
              onPressed: onToggleOrientation,
            ),
            Container(
              width: 1,
              height: 20,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              color: Colors.white.withValues(alpha: 0.14),
            ),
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
              tooltip: 'Stream quality, FPS & diagnostics',
              onPressed: onOpenStreamPanel,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: prefs.audio ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              active: prefs.audio,
              tooltip: prefs.audio ? 'Mute audio' : 'Unmute audio',
              onPressed: onToggleSound,
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: Icons.swap_vert_circle_outlined,
              tooltip: 'Clipboard & file transfers',
              onPressed: onOpenTransferPanel,
            ),
            Container(
              width: 1,
              height: 20,
              margin: const EdgeInsets.symmetric(horizontal: 6),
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

    final bg = active ? const Color(0x3360A5FA) : Colors.transparent;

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
                      fontSize: 12.5,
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
