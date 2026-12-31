import 'package:flutter/rendering.dart';

/// Pure geometry helpers for mapping normalized remote desktop coordinates
/// `[0..1] × [0..1]` onto a letterboxed `BoxFit.contain` video rect under
/// an arbitrary zoom/pan [Matrix4] transform, plus Magnifier Loupe placement
/// and cursor-follow auto-pan calculations.
class CursorGeometry {
  CursorGeometry._();

  /// Computes the rendered `BoxFit.contain` content rectangle inside [viewportSize]
  /// for a remote video stream with [videoAspectRatio] (`width / height`).
  static Rect computeVideoContentRect(
    Size viewportSize,
    double videoAspectRatio,
  ) {
    if (viewportSize.width <= 0 ||
        viewportSize.height <= 0 ||
        !videoAspectRatio.isFinite ||
        videoAspectRatio <= 0) {
      return Rect.fromLTWH(0, 0, viewportSize.width, viewportSize.height);
    }

    final viewportAspect = viewportSize.width / viewportSize.height;
    if (viewportAspect > videoAspectRatio) {
      // Pillarbox (black bars left & right)
      final height = viewportSize.height;
      final width = height * videoAspectRatio;
      final left = (viewportSize.width - width) / 2;
      return Rect.fromLTWH(left, 0, width, height);
    } else {
      // Letterbox (black bars top & bottom)
      final width = viewportSize.width;
      final height = width / videoAspectRatio;
      final top = (viewportSize.height - height) / 2;
      return Rect.fromLTWH(0, top, width, height);
    }
  }

  /// Maps a normalized `[0..1]` remote desktop coordinate onto the current
  /// on-screen viewport pixel position, accounting for [contentRect] letterboxing
  /// and the active zoom/pan [transform].
  static Offset normalizedToViewport(
    Offset normalized,
    Rect contentRect,
    Matrix4 transform,
  ) {
    final scenePoint = Offset(
      contentRect.left + normalized.dx.clamp(0.0, 1.0) * contentRect.width,
      contentRect.top + normalized.dy.clamp(0.0, 1.0) * contentRect.height,
    );
    return MatrixUtils.transformPoint(transform, scenePoint);
  }

  /// Maps a local viewport touch/click pixel position back to normalized `[0..1]`
  /// remote desktop coordinates, accounting for [transform] and [contentRect].
  static Offset viewportToNormalized(
    Offset localPosition,
    Rect contentRect,
    Matrix4 transform,
  ) {
    if (contentRect.width <= 0 || contentRect.height <= 0) {
      return const Offset(0.5, 0.5);
    }
    final inverse = Matrix4.tryInvert(transform);
    final scenePoint = inverse != null
        ? MatrixUtils.transformPoint(inverse, localPosition)
        : localPosition;
    return Offset(
      ((scenePoint.dx - contentRect.left) / contentRect.width).clamp(0.0, 1.0),
      ((scenePoint.dy - contentRect.top) / contentRect.height).clamp(0.0, 1.0),
    );
  }

  /// Computes the top-left position for a circular Magnifier Loupe of [loupeDiameter]
  /// positioned above [cursorScreenPos], automatically flipping below if near the top
  /// edge and clamping horizontally within [viewportSize].
  static Offset computeLoupePosition({
    required Offset cursorScreenPos,
    required Size viewportSize,
    double loupeDiameter = 144.0,
    double verticalGap = 28.0,
    double edgeMargin = 12.0,
    double topSafeMargin = 68.0,
  }) {
    final half = loupeDiameter / 2;
    final left = (cursorScreenPos.dx - half).clamp(
      edgeMargin,
      (viewportSize.width - loupeDiameter - edgeMargin).clamp(edgeMargin, double.infinity),
    );

    final aboveTop = cursorScreenPos.dy - loupeDiameter - verticalGap;
    final belowTop = cursorScreenPos.dy + verticalGap;
    final maxTop = (viewportSize.height - loupeDiameter - edgeMargin)
        .clamp(edgeMargin, double.infinity);

    double top;
    if (aboveTop >= topSafeMargin) {
      top = aboveTop;
    } else if (belowTop <= maxTop) {
      top = belowTop;
    } else {
      top = aboveTop.clamp(edgeMargin, maxTop);
    }

    return Offset(left, top);
  }

  /// Returns an adjusted zoom/pan [Matrix4] that keeps [cursorScreenPos] inside a
  /// comfortable margin when zoomed in (`scale > 1.05`), or `null` if no pan is needed.
  static Matrix4? computeAutoPanTransform({
    required Offset cursorScreenPos,
    required Size viewportSize,
    required Matrix4 currentTransform,
    required double scale,
    double edgeThreshold = 52.0,
  }) {
    if (scale <= 1.05) return null;

    double dx = 0;
    double dy = 0;

    if (cursorScreenPos.dx < edgeThreshold) {
      dx = edgeThreshold - cursorScreenPos.dx;
    } else if (cursorScreenPos.dx > viewportSize.width - edgeThreshold) {
      dx = (viewportSize.width - edgeThreshold) - cursorScreenPos.dx;
    }

    if (cursorScreenPos.dy < edgeThreshold) {
      dy = edgeThreshold - cursorScreenPos.dy;
    } else if (cursorScreenPos.dy > viewportSize.height - edgeThreshold) {
      dy = (viewportSize.height - edgeThreshold) - cursorScreenPos.dy;
    }

    if (dx == 0 && dy == 0) return null;

    final next = currentTransform.clone();
    final minTx = -viewportSize.width * (scale - 1);
    final minTy = -viewportSize.height * (scale - 1);
    next.storage[12] = (next.storage[12] + dx).clamp(minTx, 0.0);
    next.storage[13] = (next.storage[13] + dy).clamp(minTy, 0.0);
    return next;
  }
}
