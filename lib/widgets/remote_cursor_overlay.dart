import 'package:material_ui/material_ui.dart';

import '../models/stream_prefs.dart';
import '../theme/app_theme.dart';

/// High-contrast local vector cursor overlay with a cyan/blue visibility halo,
/// distinct drag-active ring, click ripple, and expanding Locate/Ping sonar pulse.
class RemoteCursorOverlay extends StatefulWidget {
  const RemoteCursorOverlay({
    super.key,
    required this.screenPosition,
    required this.cursorSize,
    required this.isDragging,
    required this.clickSequence,
    required this.pingSequence,
    this.showHalo = true,
  });

  final Offset screenPosition;
  final CursorSize cursorSize;
  final bool isDragging;
  final int clickSequence;
  final int pingSequence;
  final bool showHalo;

  @override
  State<RemoteCursorOverlay> createState() => _RemoteCursorOverlayState();
}

class _RemoteCursorOverlayState extends State<RemoteCursorOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _clickCtrl;
  late final AnimationController _pingCtrl;

  @override
  void initState() {
    super.initState();
    _clickCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _pingCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
    if (widget.showHalo) {
      _pingCtrl.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant RemoteCursorOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.clickSequence != oldWidget.clickSequence) {
      _clickCtrl.forward(from: 0);
    }
    if (widget.pingSequence != oldWidget.pingSequence) {
      _pingCtrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _clickCtrl.dispose();
    _pingCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = widget.cursorSize.scale;
    const baseSize = 26.0;
    final pointerSize = baseSize * scale;
    final ringColor = widget.isDragging
        ? AppTheme.warning
        : const Color(0xFF38BDF8);

    return Positioned(
      left: widget.screenPosition.dx - 44,
      top: widget.screenPosition.dy - 44,
      child: IgnorePointer(
        child: SizedBox(
          width: 88,
          height: 88,
          child: AnimatedBuilder(
            animation: Listenable.merge([_clickCtrl, _pingCtrl]),
            builder: (context, _) {
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Expanding locate/ping sonar ring centered at cursor tip (44, 44)
                  if (_pingCtrl.isAnimating)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _SonarRingPainter(
                          progress: _pingCtrl.value,
                          color: const Color(0xFF38BDF8),
                          maxRadius: 42,
                        ),
                      ),
                    ),
                  // Click ripple centered at cursor tip (44, 44)
                  if (_clickCtrl.isAnimating)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _SonarRingPainter(
                          progress: _clickCtrl.value,
                          color: ringColor,
                          maxRadius: (widget.showHalo ? 22 : 12) * scale,
                          opacityScale: widget.showHalo ? 0.85 : 0.45,
                        ),
                      ),
                    ),
                  // Persistent halo ring only shown when magnifier/highlight is enabled
                  if (widget.showHalo)
                    Positioned(
                      left: 44 - (12 * scale),
                      top: 44 - (12 * scale),
                      child: Container(
                        key: const ValueKey('cursor-halo-ring'),
                        width: 24 * scale,
                        height: 24 * scale,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: ringColor.withValues(
                            alpha: widget.isDragging ? 0.24 : 0.14,
                          ),
                          border: Border.all(
                            color: ringColor.withValues(
                              alpha: widget.isDragging ? 0.95 : 0.72,
                            ),
                            width: widget.isDragging ? 2.2 : 1.5,
                          ),
                        ),
                      ),
                    ),
                  // Crisp vector arrow whose tip sits exactly at (44, 44)
                  Positioned(
                    left: 44,
                    top: 44,
                    child: CustomPaint(
                      size: Size(pointerSize, pointerSize),
                      painter: _CursorArrowPainter(
                        fillColor: Colors.white,
                        strokeColor: const Color(0xFF09090B),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CursorArrowPainter extends CustomPainter {
  const _CursorArrowPainter({
    required this.fillColor,
    required this.strokeColor,
  });

  final Color fillColor;
  final Color strokeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(0, 18.5 * sy)
      ..lineTo(4.8 * sx, 14.2 * sy)
      ..lineTo(8.3 * sx, 21.5 * sy)
      ..lineTo(11.3 * sx, 20.0 * sy)
      ..lineTo(7.8 * sx, 12.8 * sy)
      ..lineTo(14.2 * sx, 12.8 * sy)
      ..close();

    // Subtle drop shadow for contrast on bright white pages
    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.75), 3.0, false);

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _CursorArrowPainter oldDelegate) =>
      fillColor != oldDelegate.fillColor ||
      strokeColor != oldDelegate.strokeColor;
}

class _SonarRingPainter extends CustomPainter {
  const _SonarRingPainter({
    required this.progress,
    required this.color,
    required this.maxRadius,
    this.opacityScale = 0.85,
  });

  final double progress;
  final Color color;
  final double maxRadius;
  final double opacityScale;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = 6.0 + (maxRadius - 6.0) * Curves.easeOut.transform(progress);
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    final paint = Paint()
      ..color = color.withValues(alpha: opacity * opacityScale)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * (1.0 - progress * 0.4);
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), radius, paint);
  }

  @override
  bool shouldRepaint(covariant _SonarRingPainter oldDelegate) =>
      progress != oldDelegate.progress || color != oldDelegate.color;
}
