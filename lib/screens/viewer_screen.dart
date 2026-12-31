import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/host_profile.dart';
import '../models/host_status.dart';
import '../state/session_controller.dart';
import '../widgets/connection_overlay.dart';
import '../widgets/demo_desktop_canvas.dart';
import '../widgets/display_panel_sheet.dart';
import '../widgets/stats_hud.dart';
import '../widgets/stream_panel_sheet.dart';
import '../widgets/touch_controls_overlay.dart';
import '../widgets/transfer_panel_sheet.dart';
import '../widgets/viewer_toolbar.dart';

/// Full remote desktop viewer screen with pointer/scroll/keyboard capture,
/// floating toolbar, Stats HUD, display/stream/transfer sheets, and touch controls.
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
  final _focusNode = FocusNode();
  bool _touchControlsVisible = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ??
        SessionController(
          profile: widget.profile,
          onStatusLoaded: widget.onStatusLoaded,
        );
    _controller.connect();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  Offset _normalize(Offset local, Size size) {
    if (size.width <= 0 || size.height <= 0) return const Offset(0.5, 0.5);
    return Offset(
      (local.dx / size.width).clamp(0.0, 1.0),
      (local.dy / size.height).clamp(0.0, 1.0),
    );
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final isConnected = _controller.phase == ConnectionPhase.connected;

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
                        return Listener(
                          onPointerHover: (e) {
                            if (isConnected) {
                              _controller.sendPointerMove(_normalize(e.localPosition, size));
                            }
                          },
                          onPointerMove: (e) {
                            if (isConnected) {
                              _controller.sendPointerMove(
                                _normalize(e.localPosition, size),
                                dragging: e.buttons != 0,
                              );
                            }
                          },
                          onPointerDown: (e) {
                            _focusNode.requestFocus();
                            if (!isConnected) return;
                            final button = (e.buttons & kSecondaryMouseButton) != 0
                                ? 2
                                : (e.buttons & kMiddleMouseButton) != 0
                                    ? 1
                                    : 0;
                            _controller.sendMouseButton(
                              down: true,
                              button: button,
                              normalized: _normalize(e.localPosition, size),
                            );
                          },
                          onPointerUp: (e) {
                            if (!isConnected) return;
                            _controller.sendMouseButton(
                              down: false,
                              button: 0,
                              normalized: _normalize(e.localPosition, size),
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
                          child: InteractiveViewer(
                            minScale: 1.0,
                            maxScale: 4.0,
                            child: _controller.videoView ??
                                DemoDesktopCanvas(controller: _controller),
                          ),
                        );
                      },
                    ),
                  ),

                  // Top floating toolbar
                  if (isConnected)
                    Positioned(
                      top: 14,
                      left: 16,
                      right: 16,
                      child: Center(
                        child: ViewerToolbar(
                          hostName: _controller.profile.name,
                          activeDisplay: _controller.activeDisplay,
                          prefs: _controller.prefs,
                          touchControlsVisible: _touchControlsVisible,
                          onTogglePin: _controller.toggleToolbarPinned,
                          onOpenDisplayPanel: _openDisplayPanel,
                          onOpenStreamPanel: _openStreamPanel,
                          onToggleSound: _controller.toggleAudio,
                          onOpenTransferPanel: _openTransferPanel,
                          onToggleTouchControls: () => setState(
                            () => _touchControlsVisible = !_touchControlsVisible,
                          ),
                          onDisconnect: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ),

                  // Live Stats HUD
                  if (isConnected && _controller.prefs.showHud)
                    Positioned(
                      top: 72,
                      left: 18,
                      child: StatsHud(stats: _controller.stats),
                    ),

                  // Toast notification pill
                  if (_controller.toastMessage != null)
                    Positioned(
                      bottom: _touchControlsVisible ? 140 : 24,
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

                  // Optional touch mouse + special keys bar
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
