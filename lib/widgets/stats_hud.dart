import 'package:material_ui/material_ui.dart';

import '../models/session_stats.dart';
import '../theme/app_theme.dart';

/// Compact translucent Stats HUD pill matching TailRemote's `#statsHud`.
class StatsHud extends StatelessWidget {
  const StatsHud({super.key, required this.stats});

  final SessionStats stats;

  @override
  Widget build(BuildContext context) {
    final dotColor = stats.isRelayed
        ? AppTheme.warning
        : (stats.fps > 0 ? AppTheme.success : AppTheme.accentLight);

    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xD9111115),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              stats.hudLine,
              style: const TextStyle(
                color: Color(0xFFF4F4F6),
                fontSize: 12,
                fontWeight: FontWeight.w500,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
