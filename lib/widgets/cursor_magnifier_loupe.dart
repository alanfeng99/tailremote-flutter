import 'package:material_ui/material_ui.dart';

import '../services/cursor_geometry.dart';
import '../theme/app_theme.dart';

/// Floating circular Magnifier Loupe (放大鏡) rendering a live 2.8× magnified
/// view of the remote desktop centered on the current cursor coordinate.
///
/// Shares the underlying `Texture(textureId)` on Android/iOS with zero extra
/// decode cost and uses [IgnorePointer] so it never intercepts touch gestures.
class CursorMagnifierLoupe extends StatelessWidget {
  const CursorMagnifierLoupe({
    super.key,
    required this.normalizedCursor,
    required this.cursorScreenPos,
    required this.viewportSize,
    required this.contentRect,
    required this.loupeContent,
    this.isDragging = false,
    this.diameter = 144.0,
    this.magnification = 2.8,
  });

  final Offset normalizedCursor;
  final Offset cursorScreenPos;
  final Size viewportSize;
  final Rect contentRect;
  final Widget loupeContent;
  final bool isDragging;
  final double diameter;
  final double magnification;

  @override
  Widget build(BuildContext context) {
    final pos = CursorGeometry.computeLoupePosition(
      cursorScreenPos: cursorScreenPos,
      viewportSize: viewportSize,
      loupeDiameter: diameter,
    );

    final scaledW = contentRect.width * magnification;
    final scaledH = contentRect.height * magnification;
    final half = diameter / 2;
    final offsetX = half - (normalizedCursor.dx * scaledW);
    final offsetY = half - (normalizedCursor.dy * scaledH);
    final accentColor = isDragging ? AppTheme.warning : const Color(0xFF38BDF8);

    return Positioned(
      left: pos.dx,
      top: pos.dy,
      child: IgnorePointer(
        child: Container(
          width: diameter,
          height: diameter,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF09090B),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.92),
              width: 2.5,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x99000000),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: ClipOval(
            child: Stack(
              children: [
                if (scaledW > 0 && scaledH > 0)
                  Positioned(
                    left: offsetX,
                    top: offsetY,
                    width: scaledW,
                    height: scaledH,
                    child: loupeContent,
                  ),
                // Precision center crosshair + dot inside the loupe
                Center(
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white,
                        width: 1.6,
                      ),
                      boxShadow: const [
                        BoxShadow(color: Colors.black87, blurRadius: 3),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        width: 3,
                        height: 3,
                        decoration: BoxDecoration(
                          color: accentColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
                // Subtle magnification badge at bottom of loupe
                Positioned(
                  bottom: 6,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xBF09090B),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${magnification.toStringAsFixed(1)}×',
                        style: const TextStyle(
                          color: Color(0xFFE4E4E7),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
