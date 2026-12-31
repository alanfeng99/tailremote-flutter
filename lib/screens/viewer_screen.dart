import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../models/host_status.dart';
import '../services/cursor_geometry.dart';
import '../services/touch_gesture_controller.dart';
import '../state/session_controller.dart';
import '../widgets/connection_overlay.dart';
import '../widgets/cursor_magnifier_loupe.dart';
import '../widgets/demo_desktop_canvas.dart';
import '../widgets/display_panel_sheet.dart';
import '../widgets/remote_cursor_overlay.dart';
import '../widgets/stats_hud.dart';
import '../widgets/stream_panel_sheet.dart';
import '../widgets/touch_controls_overlay.dart';
import '../widgets/transfer_panel_sheet.dart';
import '../widgets/viewer_toolbar.dart';
import '../widgets/viewer_tools_sheet.dart';

/// Full remote desktop viewer screen with mobile-safe Trackpad/Direct touch
/// gestures (preventing accidental text selection), pinch-to-zoom & pan,
/// orientation lock, collapsible floating control pill, Stats HUD, and
/// display/stream/transfer sheets.
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({
    super.key,
    required this.profile,
    this.controller,
    this.onStatusLoaded,
  });

  final HostProfile profile;
  final SessionController? controller;
  final ValueChanged<HostStatus>? onStatusLoaded;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  late final SessionController _controller;
  late final bool _ownsController;
  late final TouchGestureController _gestures;
  final _focusNode = FocusNode();
  final _transformController = TransformationController();

  bool _touchControlsVisible = false;
  bool _toolbarCollapsed = false;
  bool _landscapeLocked = false;
  bool _loupeActive = false;
  Timer? _loupeHideTimer;
  Size _lastStageSize = Size.zero;
  double _currentScale = 1.0;
  double _scaleStartZoom = 1.0;
  Offset? _lastFocalPoint;
  int _peakPointersInGesture = 0;
  bool _movedDuringGesture = false;
  Offset? _gestureStartLocal;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ??
        SessionController(
          profile: widget.profile,
          onStatusLoaded: widget.onStatusLoaded,
        );
    _gestures = TouchGestureController(
      onMove: (normalized, {dragging = false}) {
        _controller.sendPointerMove(normalized, dragging: dragging);
        _autoPanToCursor(normalized);
      },
      onButton: ({required down, required button, normalized}) =>
          _controller.sendMouseButton(
            down: down,
            button: button,
            normalized: normalized,
          ),
      onScroll: ({required dx, required dy}) =>
          _controller.sendScroll(dx: dx, dy: dy),
      onHaptic: HapticFeedback.mediumImpact,
    );
    _controller.connect();
  }

  @override
  void dispose() {
    _loupeHideTimer?.cancel();
    if (_landscapeLocked) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    _transformController.dispose();
    _focusNode.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  double get _videoAspectRatio {
    final s = _controller.stats;
    if (s.width > 0 && s.height > 0) return s.width / s.height;
    final d = _controller.activeDisplay;
    if (d != null && d.pixelWidth > 0 && d.pixelHeight > 0) {
      return d.pixelWidth / d.pixelHeight;
    }
    return 16.0 / 10.0;
  }

  Rect _contentRect(Size viewportSize) {
    if (_controller.videoView == null) {
      return Rect.fromLTWH(0, 0, viewportSize.width, viewportSize.height);
    }
    return CursorGeometry.computeVideoContentRect(viewportSize, _videoAspectRatio);
  }

  Offset _normalize(Offset local, Size size) {
    return CursorGeometry.viewportToNormalized(
      local,
      _contentRect(size),
      _transformController.value,
    );
  }

  void _showLoupeBriefly({bool linger = false}) {
    if (!_controller.prefs.magnifierEnabled) return;
    _loupeHideTimer?.cancel();
    if (!_loupeActive) {
      setState(() => _loupeActive = true);
    }
    if (linger) {
      _loupeHideTimer = Timer(const Duration(milliseconds: 1100), () {
        if (mounted) setState(() => _loupeActive = false);
      });
    }
  }

  void _autoPanToCursor(Offset normalizedCursor) {
    if (_currentScale <= 1.05 || _lastStageSize.isEmpty) return;
    final screenPos = CursorGeometry.normalizedToViewport(
      normalizedCursor,
      _contentRect(_lastStageSize),
      _transformController.value,
    );
    final adjusted = CursorGeometry.computeAutoPanTransform(
      cursorScreenPos: screenPos,
      viewportSize: _lastStageSize,
      currentTransform: _transformController.value,
      scale: _currentScale,
    );
    if (adjusted != null && mounted) {
      setState(() => _transformController.value = adjusted);
    }
  }

  void _setZoom(double targetScale, Size viewportSize) {
    final clamped = targetScale.clamp(1.0, 4.0);
    if (clamped <= 1.01) {
      _transformController.value = Matrix4.identity();
      setState(() => _currentScale = 1.0);
      return;
    }
    final cx = viewportSize.width / 2;
    final cy = viewportSize.height / 2;
    final m = Matrix4.identity()
      ..translateByDouble(cx, cy, 0, 1)
      ..scaleByDouble(clamped, clamped, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
    _transformController.value = m;
    setState(() => _currentScale = clamped);
  }

  void _toggleZoom(Size viewportSize) {
    if (_currentScale > 1.05) {
      _setZoom(1.0, viewportSize);
    } else {
      _setZoom(2.0, viewportSize);
    }
  }

  void _toggleOrientation() {
    setState(() => _landscapeLocked = !_landscapeLocked);
    if (_landscapeLocked) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      _controller.showToast('Locked to Landscape');
    } else {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      _controller.showToast('Auto-rotation enabled');
    }
  }

  void _openDisplayPanel() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DisplayPanelSheet(controller: _controller),
    );
  }

  void _openStreamPanel() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StreamPanelSheet(controller: _controller),
    );
  }

  void _openTransferPanel() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TransferPanelSheet(controller: _controller),
    );
  }

  void _openToolsSheet(Size screenSize) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ViewerToolsSheet(
        controller: _controller,
        dragLocked: _gestures.dragLocked,
        isZoomed: _currentScale > 1.05,
        isLandscapeLocked: _landscapeLocked,
        onToggleDragLock: () {
          setState(() {
            _gestures.setDragLock(!_gestures.dragLocked);
          });
          HapticFeedback.selectionClick();
          _controller.showToast(
            _gestures.dragLocked
                ? 'Drag mode ON (select text / move windows)'
                : 'Drag mode OFF',
          );
        },
        onToggleZoom: () => _toggleZoom(screenSize),
        onToggleOrientation: _toggleOrientation,
        onOpenDisplayPanel: _openDisplayPanel,
        onOpenStreamPanel: _openStreamPanel,
        onOpenTransferPanel: _openTransferPanel,
      ),
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (_controller.phase != ConnectionPhase.connected) {
      return KeyEventResult.ignored;
    }
    final code = event.logicalKey.keyLabel;
    if (code.isEmpty) return KeyEventResult.ignored;

    if (event is KeyDownEvent) {
      _controller.sendKey(code: code, down: true);
      return KeyEventResult.handled;
    }
    if (event is KeyRepeatEvent) {
      _controller.sendKey(code: code, down: true, repeat: true);
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) {
      _controller.sendKey(code: code, down: false);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _applyPinchAndPan(ScaleUpdateDetails details, Size size) {
    final nextScale = (_scaleStartZoom * details.scale).clamp(1.0, 4.0);
    final focal = details.localFocalPoint;
    final prevFocal = _lastFocalPoint ?? focal;
    final panDelta = focal - prevFocal;
    _lastFocalPoint = focal;

    if ((details.scale - 1.0).abs() > 0.04 || _currentScale > 1.05) {
      final current = _transformController.value.clone();
      final ratio = nextScale / (_currentScale > 0 ? _currentScale : 1.0);
      final updated = Matrix4.identity()
        ..translateByDouble(focal.dx + panDelta.dx, focal.dy + panDelta.dy, 0, 1)
        ..scaleByDouble(ratio, ratio, 1, 1)
        ..translateByDouble(-focal.dx, -focal.dy, 0, 1)
        ..multiply(current);

      if (nextScale <= 1.02) {
        _transformController.value = Matrix4.identity();
        setState(() => _currentScale = 1.0);
      } else {
        // Clamp translation so canvas never leaves viewport completely
        final tx = updated.storage[12].clamp(-size.width * (nextScale - 1), 0.0);
        final ty = updated.storage[13].clamp(-size.height * (nextScale - 1), 0.0);
        updated.storage[12] = tx;
        updated.storage[13] = ty;
        _transformController.value = updated;
        setState(() => _currentScale = nextScale);
      }
    } else {
      // Two-finger scroll when not pinching
      _gestures.handleTwoFingerScroll(panDelta);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final isConnected = _controller.phase == ConnectionPhase.connected;
        final touchMode = _controller.prefs.touchMode;
        final screenSize = MediaQuery.sizeOf(context);

        return Scaffold(
          backgroundColor: const Color(0xFF09090B),
          body: SafeArea(
            child: Focus(
              focusNode: _focusNode,
              autofocus: true,
              onKeyEvent: _handleKeyEvent,
              child: Stack(
                children: [
                  // Interactive remote desktop stage
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final size = Size(constraints.maxWidth, constraints.maxHeight);
                        _lastStageSize = size;
                        final contentRect = _contentRect(size);
                        final videoContent = _controller.videoView ??
                            DemoDesktopCanvas(controller: _controller);
                        final cursorScreenPos = CursorGeometry.normalizedToViewport(
                          _controller.cursorPosition,
                          contentRect,
                          _transformController.value,
                        );
                        final showLoupe = isConnected &&
                            _controller.prefs.magnifierEnabled &&
                            (_loupeActive || _gestures.isDragging);

                        return Stack(
                          children: [
                            Positioned.fill(
                              child: Listener(
                          // Desktop mouse events pass through natively; touch is handled by GestureDetector below.
                          onPointerHover: (e) {
                            if (isConnected && e.kind == PointerDeviceKind.mouse) {
                              final norm = _normalize(e.localPosition, size);
                              _gestures.syncCursor(norm);
                              _controller.sendPointerMove(norm);
                            }
                          },
                          onPointerMove: (e) {
                            if (isConnected && e.kind == PointerDeviceKind.mouse) {
                              final norm = _normalize(e.localPosition, size);
                              _gestures.syncCursor(norm);
                              _controller.sendPointerMove(
                                norm,
                                dragging: e.buttons != 0,
                              );
                            }
                          },
                          onPointerDown: (e) {
                            _focusNode.requestFocus();
                            if (!isConnected || e.kind != PointerDeviceKind.mouse) {
                              return;
                            }
                            final button = (e.buttons & kSecondaryMouseButton) != 0
                                ? 2
                                : (e.buttons & kMiddleMouseButton) != 0
                                    ? 1
                                    : 0;
                            final norm = _normalize(e.localPosition, size);
                            _gestures.syncCursor(norm);
                            _controller.sendMouseButton(
                              down: true,
                              button: button,
                              normalized: norm,
                            );
                          },
                          onPointerUp: (e) {
                            if (!isConnected || e.kind != PointerDeviceKind.mouse) {
                              return;
                            }
                            final norm = _normalize(e.localPosition, size);
                            _controller.sendMouseButton(
                              down: false,
                              button: 0,
                              normalized: norm,
                            );
                          },
                          onPointerSignal: (signal) {
                            if (!isConnected) return;
                            if (signal is PointerScrollEvent) {
                              _controller.sendScroll(
                                dx: signal.scrollDelta.dx,
                                dy: signal.scrollDelta.dy,
                              );
                            }
                          },
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (details) {
                              if (!isConnected) return;
                              if (details.kind == PointerDeviceKind.mouse) return;
                              _gestures.handleSingleTap(
                                mode: touchMode,
                                normalizedPosition:
                                    _normalize(details.localPosition, size),
                              );
                            },
                            onLongPressStart: (details) {
                              if (!isConnected) return;
                              _showLoupeBriefly();
                              _gestures.handleLongPressStart(
                                mode: touchMode,
                                normalizedPosition:
                                    _normalize(details.localPosition, size),
                              );
                            },
                            onLongPressMoveUpdate: (details) {
                              if (!isConnected) return;
                              _showLoupeBriefly();
                              _gestures.handleLongPressMoveUpdate(
                                mode: touchMode,
                                deltaPixels: details.offsetFromOrigin,
                                normalizedPosition:
                                    _normalize(details.localPosition, size),
                                viewportSize: size,
                              );
                            },
                            onLongPressEnd: (_) {
                              if (!isConnected) return;
                              _gestures.handleLongPressEnd();
                              _showLoupeBriefly(linger: true);
                            },
                            onScaleStart: (details) {
                              if (!isConnected) return;
                              _peakPointersInGesture = details.pointerCount;
                              _movedDuringGesture = false;
                              _scaleStartZoom = _currentScale;
                              _lastFocalPoint = details.localFocalPoint;
                              _gestureStartLocal = details.localFocalPoint;
                              if (details.pointerCount == 1) {
                                _gestures.handleSingleDragStart(
                                  mode: touchMode,
                                  normalizedPosition:
                                      _normalize(details.localFocalPoint, size),
                                );
                              }
                            },
                            onScaleUpdate: (details) {
                              if (!isConnected) return;
                              if (details.pointerCount > _peakPointersInGesture) {
                                _peakPointersInGesture = details.pointerCount;
                              }
                              final delta = details.localFocalPoint -
                                  (_lastFocalPoint ?? details.localFocalPoint);
                              if ((details.localFocalPoint -
                                          (_gestureStartLocal ??
                                              details.localFocalPoint))
                                      .distance >
                                  6) {
                                _movedDuringGesture = true;
                              }

                              if (details.pointerCount >= 2) {
                                // Release any accidental single-finger drag before pinch/scroll
                                _gestures.handleSingleDragEnd();
                                _applyPinchAndPan(details, size);
                              } else {
                                _lastFocalPoint = details.localFocalPoint;
                                _showLoupeBriefly();
                                _gestures.handleSingleDragUpdate(
                                  mode: touchMode,
                                  deltaPixels: delta,
                                  normalizedPosition:
                                      _normalize(details.localFocalPoint, size),
                                  viewportSize: size,
                                );
                              }
                            },
                            onScaleEnd: (_) {
                              if (!isConnected) return;
                              if (_peakPointersInGesture >= 2 &&
                                  !_movedDuringGesture) {
                                _gestures.handleTwoFingerTap(
                                  mode: touchMode,
                                  normalizedPosition: _gestureStartLocal != null
                                      ? _normalize(_gestureStartLocal!, size)
                                      : null,
                                );
                              }
                              _gestures.handleSingleDragEnd();
                              if (_movedDuringGesture) {
                                _showLoupeBriefly(linger: true);
                              }
                              _lastFocalPoint = null;
                              _gestureStartLocal = null;
                              _peakPointersInGesture = 0;
                            },
                            child: ClipRect(
                              child: Transform(
                                transform: _transformController.value,
                                child: SizedBox.expand(child: videoContent),
                              ),
                            ),
                          ),
                        ),
                            ),
                            if (isConnected && !_controller.cursorEmbedded)
                              RemoteCursorOverlay(
                                screenPosition: cursorScreenPos,
                                cursorSize: _controller.prefs.cursorSize,
                                isDragging: _gestures.isDragging ||
                                    _gestures.dragLocked,
                                clickSequence: _controller.clickSequence,
                                pingSequence: _controller.pingSequence,
                                showHalo: _controller.prefs.magnifierEnabled,
                              ),
                            if (showLoupe)
                              CursorMagnifierLoupe(
                                normalizedCursor: _controller.cursorPosition,
                                cursorScreenPos: cursorScreenPos,
                                viewportSize: size,
                                contentRect: contentRect,
                                isDragging: _gestures.isDragging ||
                                    _gestures.dragLocked,
                                loupeContent: _controller.loupeVideoView ??
                                    DemoDesktopCanvas(controller: _controller),
                              ),
                          ],
                        );
                      },
                    ),
                  ),

                  // Minimalist collapsible floating top bar
                  if (isConnected)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ViewerToolbar(
                        hostName: _controller.profile.name,
                        stats: _controller.stats,
                        prefs: _controller.prefs,
                        collapsed: _toolbarCollapsed,
                        dragLocked: _gestures.dragLocked,
                        touchControlsVisible: _touchControlsVisible,
                        onToggleCollapsed: () => setState(
                          () => _toolbarCollapsed = !_toolbarCollapsed,
                        ),
                        onToggleMagnifier: () {
                          HapticFeedback.selectionClick();
                          final next = !_controller.prefs.magnifierEnabled;
                          _controller.setMagnifierEnabled(next);
                          if (!next) {
                            _loupeHideTimer?.cancel();
                            if (_loupeActive) {
                              setState(() => _loupeActive = false);
                            }
                          }
                        },
                        onToggleTouchControls: () => setState(
                          () => _touchControlsVisible = !_touchControlsVisible,
                        ),
                        onOpenToolsSheet: () => _openToolsSheet(screenSize),
                        onDisconnect: () => Navigator.of(context).pop(),
                      ),
                    ),

                  // Live Stats HUD
                  if (isConnected && _controller.prefs.showHud)
                    Positioned(
                      top: _toolbarCollapsed ? 46 : 68,
                      left: 16,
                      child: StatsHud(stats: _controller.stats),
                    ),

                  // Toast notification pill
                  if (_controller.toastMessage != null)
                    Positioned(
                      bottom: _touchControlsVisible ? 120 : 20,
                      left: 16,
                      right: 16,
                      child: Center(
                        child: Material(
                          color: const Color(0xEE18181D),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    _controller.toastMessage!,
                                    style: const TextStyle(
                                      color: Color(0xFFF4F4F6),
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: _controller.dismissToast,
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: Color(0xFFA1A1AA),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Optional compact keyboard & modifier bar
                  if (isConnected && _touchControlsVisible)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: TouchControlsOverlay(controller: _controller),
                    ),

                  // Connection / Direct Auth / Unlock / Error overlay
                  if (!isConnected)
                    Positioned.fill(
                      child: ConnectionOverlay(
                        controller: _controller,
                        onBack: () => Navigator.of(context).pop(),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
