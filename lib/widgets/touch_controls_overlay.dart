import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../models/wire_message.dart';
import '../state/session_controller.dart';

/// Floating touch mouse buttons + OS-aware modifier & special keys bar
/// (`⌘ ⌃ ⌥ ⇧ Esc Tab Ctrl+Alt+Del`) mirroring `web/mobile-ui.js`.
class TouchControlsOverlay extends StatefulWidget {
  const TouchControlsOverlay({super.key, required this.controller});

  final SessionController controller;

  @override
  State<TouchControlsOverlay> createState() => _TouchControlsOverlayState();
}

class _TouchControlsOverlayState extends State<TouchControlsOverlay> {
  int _activeModifiers = 0;

  void _toggleModifier(int mask) {
    setState(() {
      if ((_activeModifiers & mask) != 0) {
        _activeModifiers &= ~mask;
      } else {
        _activeModifiers |= mask;
      }
    });
  }

  void _tapKey(String code) {
    widget.controller.sendKey(code: code, down: true, modifiers: _activeModifiers);
    widget.controller.sendKey(code: code, down: false, modifiers: _activeModifiers);
  }

  @override
  Widget build(BuildContext context) {
    final platform =
        widget.controller.hostStatus?.platform ?? widget.controller.profile.platform;
    final isMac = platform == HostPlatform.macos;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Floating mouse dock
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xE6141418),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MouseDockButton(
                      label: 'L',
                      tooltip: 'Left click',
                      onDown: () => widget.controller.sendMouseButton(
                        down: true,
                        button: 0,
                        modifiers: _activeModifiers,
                      ),
                      onUp: () => widget.controller.sendMouseButton(
                        down: false,
                        button: 0,
                        modifiers: _activeModifiers,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _MouseDockButton(
                      label: '⇅',
                      tooltip: 'Scroll down',
                      onDown: () => widget.controller.sendScroll(
                        dx: 0,
                        dy: 120,
                        modifiers: _activeModifiers,
                      ),
                      onUp: () {},
                    ),
                    const SizedBox(width: 6),
                    _MouseDockButton(
                      label: 'R',
                      tooltip: 'Right click',
                      onDown: () => widget.controller.sendMouseButton(
                        down: true,
                        button: 2,
                        modifiers: _activeModifiers,
                      ),
                      onUp: () => widget.controller.sendMouseButton(
                        down: false,
                        button: 2,
                        modifiers: _activeModifiers,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Special keys bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xE6141418),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _KeyChip(
                    label: isMac ? '⌘' : 'Win',
                    active: (_activeModifiers & KeyModifiers.meta) != 0,
                    onTap: () => _toggleModifier(KeyModifiers.meta),
                  ),
                  _KeyChip(
                    label: isMac ? '⌃' : 'Ctrl',
                    active: (_activeModifiers & KeyModifiers.control) != 0,
                    onTap: () => _toggleModifier(KeyModifiers.control),
                  ),
                  _KeyChip(
                    label: isMac ? '⌥' : 'Alt',
                    active: (_activeModifiers & KeyModifiers.alt) != 0,
                    onTap: () => _toggleModifier(KeyModifiers.alt),
                  ),
                  _KeyChip(
                    label: isMac ? '⇧' : 'Shift',
                    active: (_activeModifiers & KeyModifiers.shift) != 0,
                    onTap: () => _toggleModifier(KeyModifiers.shift),
                  ),
                  const SizedBox(width: 6),
                  _KeyChip(label: 'Esc', onTap: () => _tapKey('Escape')),
                  _KeyChip(label: 'Tab', onTap: () => _tapKey('Tab')),
                  _KeyChip(label: 'Enter', onTap: () => _tapKey('Enter')),
                  _KeyChip(label: 'Space', onTap: () => _tapKey('Space')),
                  if (platform == HostPlatform.windows)
                    _KeyChip(
                      label: 'Ctrl+Alt+Del',
                      onTap: widget.controller.sendCtrlAltDel,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MouseDockButton extends StatelessWidget {
  const _MouseDockButton({
    required this.label,
    required this.tooltip,
    required this.onDown,
    required this.onUp,
  });

  final String label;
  final String tooltip;
  final VoidCallback onDown;
  final VoidCallback onUp;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTapDown: (_) => onDown(),
        onTapUp: (_) => onUp(),
        onTapCancel: onUp,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF23232A),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFFF4F4F6),
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyChip extends StatelessWidget {
  const _KeyChip({
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: active ? const Color(0xFF3B82F6) : const Color(0xFF23232A),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : const Color(0xFFE4E4E7),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
