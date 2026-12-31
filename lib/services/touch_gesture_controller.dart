import 'dart:ui';

import '../models/stream_prefs.dart';

/// Pure-Dart touch & pointer gesture state machine for TailRemote mobile viewers.
///
/// Prevents accidental text selection on remote macOS/Windows/Linux desktops:
/// - In **Trackpad mode** (default on mobile):
///   - Single-finger drag moves the remote cursor WITHOUT pressing mouse-down.
///   - Single tap sends left-click (down + up).
///   - Two-finger tap sends right-click (down + up).
///   - Two-finger drag sends smooth scroll (NO mouse-down).
///   - Deliberate long-press-drag OR Drag Lock mode sends left mouse-down + move + up.
/// - In **Direct Touch mode**:
///   - Single tap moves cursor to the exact point and sends left-click.
///   - Single-finger drag moves cursor (or pans when zoomed) WITHOUT mouse-down
///     unless Drag Lock or deliberate long-press-drag is active.
///   - Two-finger tap sends right-click; two-finger drag scrolls.
class TouchGestureController {
  TouchGestureController({
    required this.onMove,
    required this.onButton,
    required this.onScroll,
    this.onHaptic,
    this.trackpadSensitivity = 1.35,
  });

  final void Function(Offset normalized, {bool dragging}) onMove;
  final void Function({required bool down, required int button, Offset? normalized}) onButton;
  final void Function({required double dx, required double dy}) onScroll;
  final VoidCallback? onHaptic;
  final double trackpadSensitivity;

  Offset _cursor = const Offset(0.5, 0.5);
  bool _dragLocked = false;
  bool _longPressDragging = false;
  bool _mouseButtonHeld = false;

  Offset get cursor => _cursor;
  bool get dragLocked => _dragLocked;
  bool get isDragging => _mouseButtonHeld;

  void syncCursor(Offset normalized) {
    _cursor = _clamp(normalized);
  }

  /// Toggles explicit Drag Hold mode (for deliberate text selection or window dragging).
  void setDragLock(bool enabled) {
    if (_dragLocked == enabled) return;
    _dragLocked = enabled;
    if (!enabled && _mouseButtonHeld) {
      _mouseButtonHeld = false;
      onButton(down: false, button: 0, normalized: _cursor);
    }
  }

  /// Single-finger tap: left click (down + up).
  void handleSingleTap({
    required TouchInputMode mode,
    required Offset normalizedPosition,
  }) {
    if (mode == TouchInputMode.direct) {
      _cursor = _clamp(normalizedPosition);
      onMove(_cursor, dragging: false);
    }
    onButton(down: true, button: 0, normalized: _cursor);
    onButton(down: false, button: 0, normalized: _cursor);
  }

  /// Two-finger tap: right click (down + up).
  void handleTwoFingerTap({
    required TouchInputMode mode,
    Offset? normalizedPosition,
  }) {
    if (mode == TouchInputMode.direct && normalizedPosition != null) {
      _cursor = _clamp(normalizedPosition);
      onMove(_cursor, dragging: false);
    }
    onHaptic?.call();
    onButton(down: true, button: 2, normalized: _cursor);
    onButton(down: false, button: 2, normalized: _cursor);
  }

  /// Single-finger drag start (only presses left mouse button if Drag Lock is explicitly ON).
  void handleSingleDragStart({
    required TouchInputMode mode,
    required Offset normalizedPosition,
  }) {
    if (mode == TouchInputMode.direct) {
      _cursor = _clamp(normalizedPosition);
      onMove(_cursor, dragging: false);
    }
    if (_dragLocked && !_mouseButtonHeld) {
      _mouseButtonHeld = true;
      onButton(down: true, button: 0, normalized: _cursor);
    }
  }

  /// Single-finger drag update:
  /// - In Trackpad mode: relative cursor motion (NO mouse-down unless Drag Lock is ON).
  /// - In Direct mode: moves cursor to touch point (NO mouse-down unless Drag Lock is ON).
  void handleSingleDragUpdate({
    required TouchInputMode mode,
    required Offset deltaPixels,
    required Offset normalizedPosition,
    required Size viewportSize,
  }) {
    if (mode == TouchInputMode.trackpad) {
      final w = viewportSize.width > 0 ? viewportSize.width : 1.0;
      final h = viewportSize.height > 0 ? viewportSize.height : 1.0;
      final next = Offset(
        _cursor.dx + (deltaPixels.dx / w) * trackpadSensitivity,
        _cursor.dy + (deltaPixels.dy / h) * trackpadSensitivity,
      );
      _cursor = _clamp(next);
    } else {
      _cursor = _clamp(normalizedPosition);
    }
    onMove(_cursor, dragging: _mouseButtonHeld);
  }

  void handleSingleDragEnd() {
    if (_mouseButtonHeld) {
      _mouseButtonHeld = false;
      onButton(down: false, button: 0, normalized: _cursor);
    }
  }

  /// Deliberate long-press start: engages left mouse-down with haptic confirmation
  /// so the user can intentionally drag-select text or move a window.
  void handleLongPressStart({
    required TouchInputMode mode,
    required Offset normalizedPosition,
  }) {
    if (mode == TouchInputMode.direct) {
      _cursor = _clamp(normalizedPosition);
      onMove(_cursor, dragging: false);
    }
    _longPressDragging = true;
    _mouseButtonHeld = true;
    onHaptic?.call();
    onButton(down: true, button: 0, normalized: _cursor);
  }

  void handleLongPressMoveUpdate({
    required TouchInputMode mode,
    required Offset deltaPixels,
    required Offset normalizedPosition,
    required Size viewportSize,
  }) {
    if (!_longPressDragging) return;
    handleSingleDragUpdate(
      mode: mode,
      deltaPixels: deltaPixels,
      normalizedPosition: normalizedPosition,
      viewportSize: viewportSize,
    );
  }

  void handleLongPressEnd() {
    if (!_longPressDragging) return;
    _longPressDragging = false;
    if (_mouseButtonHeld) {
      _mouseButtonHeld = false;
      onButton(down: false, button: 0, normalized: _cursor);
    }
  }

  /// Two-finger scroll update (vertical & horizontal, never presses mouse button).
  void handleTwoFingerScroll(Offset deltaPixels) {
    if (deltaPixels.dx.abs() < 0.2 && deltaPixels.dy.abs() < 0.2) return;
    // Natural scrolling direction for macOS/remote desktop
    onScroll(dx: -deltaPixels.dx * 1.4, dy: -deltaPixels.dy * 1.4);
  }

  static Offset _clamp(Offset o) =>
      Offset(o.dx.clamp(0.0, 1.0), o.dy.clamp(0.0, 1.0));
}
