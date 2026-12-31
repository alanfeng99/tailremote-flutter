import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tailremote_flutter/services/cursor_geometry.dart';

void main() {
  group('CursorGeometry', () {
    test('computes letterboxed content rect on portrait phone and pillarboxed on ultrawide', () {
      // Portrait 384x832 viewing 16:10 MacBook display
      final portraitRect = CursorGeometry.computeVideoContentRect(
        const Size(384, 832),
        1.6,
      );
      expect(portraitRect.left, closeTo(0, 0.01));
      expect(portraitRect.width, closeTo(384, 0.01));
      expect(portraitRect.height, closeTo(240, 0.01));
      expect(portraitRect.top, closeTo((832 - 240) / 2, 0.01));

      // Landscape 900x400 viewing 16:10 display -> pillarboxed
      final landscapeRect = CursorGeometry.computeVideoContentRect(
        const Size(900, 400),
        1.6,
      );
      expect(landscapeRect.top, closeTo(0, 0.01));
      expect(landscapeRect.height, closeTo(400, 0.01));
      expect(landscapeRect.width, closeTo(640, 0.01));
      expect(landscapeRect.left, closeTo((900 - 640) / 2, 0.01));
    });

    test('round-trips normalized <-> viewport coordinates under letterbox and 2x zoom', () {
      final contentRect = CursorGeometry.computeVideoContentRect(
        const Size(400, 800),
        2.0, // 400x200 centered at top=300
      );
      final transform = Matrix4.identity()
        ..translateByDouble(-100, -150, 0, 1)
        ..scaleByDouble(2.0, 2.0, 1, 1);

      const original = Offset(0.75, 0.25);
      final screen = CursorGeometry.normalizedToViewport(
        original,
        contentRect,
        transform,
      );
      final back = CursorGeometry.viewportToNormalized(
        screen,
        contentRect,
        transform,
      );

      expect(back.dx, closeTo(original.dx, 0.001));
      expect(back.dy, closeTo(original.dy, 0.001));
    });

    test('clamps Magnifier Loupe inside screen edges and flips below near top edge', () {
      const viewport = Size(384, 832);

      // Near top-left edge: should flip below cursor and clamp left >= 12
      final topLeftLoupe = CursorGeometry.computeLoupePosition(
        cursorScreenPos: const Offset(20, 90),
        viewportSize: viewport,
        loupeDiameter: 144,
      );
      expect(topLeftLoupe.dx, greaterThanOrEqualTo(12));
      expect(topLeftLoupe.dy, greaterThan(90)); // flipped below

      // Near right-middle edge: should sit above cursor and clamp right edge inside 384
      final rightMidLoupe = CursorGeometry.computeLoupePosition(
        cursorScreenPos: const Offset(370, 500),
        viewportSize: viewport,
        loupeDiameter: 144,
      );
      expect(rightMidLoupe.dx + 144, lessThanOrEqualTo(384 - 12));
      expect(rightMidLoupe.dy + 144, lessThan(500)); // positioned above
    });

    test('auto-pans zoomed viewport when cursor nears screen edge', () {
      const viewport = Size(400, 800);
      final initial = Matrix4.identity()
        ..translateByDouble(-100, -100, 0, 1)
        ..scaleByDouble(2.0, 2.0, 1, 1);

      // Cursor safely in center -> no pan needed
      expect(
        CursorGeometry.computeAutoPanTransform(
          cursorScreenPos: const Offset(200, 400),
          viewportSize: viewport,
          currentTransform: initial,
          scale: 2.0,
        ),
        isNull,
      );

      // Cursor near right edge -> pans left (more negative tx)
      final panned = CursorGeometry.computeAutoPanTransform(
        cursorScreenPos: const Offset(390, 400),
        viewportSize: viewport,
        currentTransform: initial,
        scale: 2.0,
      );
      expect(panned, isNotNull);
      expect(panned!.storage[12], lessThan(initial.storage[12]));
    });
  });
}
