import 'package:material_ui/material_ui.dart';

import '../state/session_controller.dart';
import '../theme/app_theme.dart';

/// Interactive remote desktop viewport for the built-in Demo Host and live
/// signaling preview. Displays the active display's resolution/mode, live
/// local cursor tracking, and recent binary WireCodec input events.
class DemoDesktopCanvas extends StatelessWidget {
  const DemoDesktopCanvas({super.key, required this.controller});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final display = controller.activeDisplay;
    final stats = controller.stats;
    final cursor = controller.cursorPosition;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;

        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF0B1120),
                Color(0xFF111827),
                Color(0xFF09090B),
              ],
            ),
          ),
          child: Stack(
            children: [
              // Subtle desktop wallpaper grid glow
              Positioned.fill(
                child: CustomPaint(painter: _WallpaperGridPainter()),
              ),
              // Simulated macOS / Desktop window preview
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xE614151B),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 32,
                            offset: Offset(0, 14),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Window title bar
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                            ),
                            child: Row(
                              children: [
                                _TrafficDot(color: const Color(0xFFFF5F57)),
                                const SizedBox(width: 7),
                                _TrafficDot(color: const Color(0xFFFEBC2E)),
                                const SizedBox(width: 7),
                                _TrafficDot(color: const Color(0xFF28C840)),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    '${controller.profile.name} — ${display?.name ?? "Display"}',
                                    style: const TextStyle(
                                      color: Color(0xFFE4E4E7),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppTheme.accent.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    controller.prefs.modeLabel,
                                    style: const TextStyle(
                                      color: AppTheme.accentLight,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  controller.profile.isDemo
                                      ? 'Interactive TailRemote Session Preview'
                                      : 'TailRTC Signaling Connected',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  display != null
                                      ? '${display.metaLabel} · ${stats.codec} · ${stats.formattedPath}'
                                      : 'Connected',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.68),
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF09090B),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.08),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '\$ tailremote status',
                                        style: TextStyle(
                                          color: AppTheme.accentLight,
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Cursor: (${(cursor.dx * 100).round()}%, ${(cursor.dy * 100).round()}%)  ·  Wire packets: ${controller.packetsSent}',
                                        style: const TextStyle(
                                          color: Color(0xFFD4D4D8),
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                        ),
                                      ),
                                      if (controller.recentInputLog.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        for (final entry in controller.recentInputLog.take(3))
                                          Text(
                                            '→ $entry',
                                            style: TextStyle(
                                              color: AppTheme.success.withValues(alpha: 0.9),
                                              fontFamily: 'monospace',
                                              fontSize: 11.5,
                                            ),
                                          ),
                                      ] else ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          'Move, click, scroll, or open the toolbar to test TailRemote binary input & controls.',
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.55),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Local 120fps-style cursor indicator
              if (!controller.cursorEmbedded)
                Positioned(
                  left: (cursor.dx * width).clamp(0.0, width - 20),
                  top: (cursor.dy * height).clamp(0.0, height - 20),
                  child: const IgnorePointer(
                    child: Icon(
                      Icons.near_me_rounded,
                      size: 20,
                      color: Colors.white,
                      shadows: [
                        Shadow(color: Colors.black87, blurRadius: 4),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TrafficDot extends StatelessWidget {
  const _TrafficDot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 11,
      height: 11,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _WallpaperGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 1;
    const step = 48.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
