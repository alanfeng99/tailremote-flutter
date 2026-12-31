import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../models/session_stats.dart';
import '../models/stream_prefs.dart';
import '../theme/app_theme.dart';

/// Minimalist, calm floating top bar designed with generous breathing room
/// for portrait (~384–412dp) and landscape mobile viewports.
///
/// Shows at most 3 well-spaced elements:
/// - Left: Back button + subtle live status pill (tap to collapse chrome)
/// - Right: Keyboard toggle + Tools/Settings button (all >= 42x42dp tap targets)
class ViewerToolbar extends StatelessWidget {
  const ViewerToolbar({
    super.key,
    required this.hostName,
    required this.stats,
    required this.prefs,
    required this.collapsed,
    required this.dragLocked,
    required this.touchControlsVisible,
    required this.onToggleCollapsed,
    required this.onToggleTouchControls,
    required this.onOpenToolsSheet,
    required this.onDisconnect,
  });

  final String hostName;
  final SessionStats stats;
  final StreamPrefs prefs;
  final bool collapsed;
  final bool dragLocked;
  final bool touchControlsVisible;
  final VoidCallback onToggleCollapsed;
  final VoidCallback onToggleTouchControls;
  final VoidCallback onOpenToolsSheet;
  final VoidCallback onDisconnect;

  String get _statusLabel {
    if (stats.height > 0 && stats.fps > 0) {
      return '${stats.height}p · ${stats.fps.round()}fps';
    }
    return hostName;
  }

  @override
  Widget build(BuildContext context) {
    if (collapsed) {
      return Center(
        child: _FrostedPill(
          onTap: onToggleCollapsed,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: AppTheme.success,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 24,
                height: 3.5,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          _CircleControlButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Disconnect from $hostName',
            onPressed: onDisconnect,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: _FrostedPill(
                onTap: onToggleCollapsed,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: dragLocked ? AppTheme.warning : AppTheme.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        dragLocked ? 'Drag Mode · $_statusLabel' : _statusLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFF4F4F6),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.keyboard_arrow_up_rounded,
                      size: 16,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _CircleControlButton(
            icon: Icons.keyboard_rounded,
            tooltip: 'Keyboard & shortcuts',
            active: touchControlsVisible,
            onPressed: onToggleTouchControls,
          ),
          const SizedBox(width: 10),
          _CircleControlButton(
            icon: Icons.tune_rounded,
            tooltip: 'Controls, display & stream settings',
            onPressed: onOpenToolsSheet,
          ),
        ],
      ),
    );
  }
}

class _FrostedPill extends StatelessWidget {
  const _FrostedPill({
    required this.child,
    required this.padding,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Material(
          color: const Color(0xBD141418),
          child: InkWell(
            onTap: onTap,
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _CircleControlButton extends StatelessWidget {
  const _CircleControlButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Material(
            color: active ? const Color(0xCC2563EB) : const Color(0xBD141418),
            child: InkWell(
              onTap: onPressed,
              child: Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active
                        ? const Color(0x9993C5FD)
                        : Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: active ? Colors.white : const Color(0xFFF4F4F6),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
