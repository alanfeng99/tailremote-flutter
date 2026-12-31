import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../models/wire_message.dart';
import '../state/session_controller.dart';

/// Compact floating keyboard text input + OS-aware modifier & navigation keys
/// (`⌘ ⌃ ⌥ ⇧ Esc Tab Copy Paste ◀ ▲ ▼ ▶`) plus quick L/R mouse buttons.
class TouchControlsOverlay extends StatefulWidget {
  const TouchControlsOverlay({super.key, required this.controller});

  final SessionController controller;

  @override
  State<TouchControlsOverlay> createState() => _TouchControlsOverlayState();
}

class _TouchControlsOverlayState extends State<TouchControlsOverlay> {
  int _activeModifiers = 0;
  bool _showTextField = false;
  final _textCtrl = TextEditingController();
  final _textFocus = FocusNode();

  @override
  void dispose() {
    _textCtrl.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  void _toggleModifier(int mask) {
    HapticFeedback.selectionClick();
    setState(() {
      if ((_activeModifiers & mask) != 0) {
        _activeModifiers &= ~mask;
      } else {
        _activeModifiers |= mask;
      }
    });
  }

  void _tapKey(String code, {int? overrideModifiers}) {
    final mods = overrideModifiers ?? _activeModifiers;
    widget.controller.sendKey(code: code, down: true, modifiers: mods);
    widget.controller.sendKey(code: code, down: false, modifiers: mods);
  }

  void _sendShortcut(String code, bool isMac) {
    final mod = isMac ? KeyModifiers.meta : KeyModifiers.control;
    _tapKey(code, overrideModifiers: mod);
  }

  void _submitText(String value) {
    if (value.isNotEmpty) {
      widget.controller.sendText(value);
      _textCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final platform =
        widget.controller.hostStatus?.platform ?? widget.controller.profile.platform;
    final isMac = platform == HostPlatform.macos;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        12 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_showTextField) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xF0141418),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textCtrl,
                      focusNode: _textFocus,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      decoration: const InputDecoration(
                        hintText: 'Type text to send to remote desktop…',
                        hintStyle: TextStyle(color: Color(0xFF9CA3AF)),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (value) {
                        _submitText(value);
                        _textFocus.requestFocus();
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: 'Send text',
                    icon: const Icon(Icons.send_rounded, size: 18, color: Color(0xFF93C5FD)),
                    onPressed: () => _submitText(_textCtrl.text),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Compact modifier, navigation & quick mouse bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xEA141418),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _KeyChip(
                    label: 'Aa',
                    active: _showTextField,
                    onTap: () {
                      setState(() => _showTextField = !_showTextField);
                      if (_showTextField) {
                        Future<void>.delayed(
                          const Duration(milliseconds: 50),
                          () => _textFocus.requestFocus(),
                        );
                      }
                    },
                  ),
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
                  _KeyChip(
                    label: 'Copy',
                    onTap: () => _sendShortcut('KeyC', isMac),
                  ),
                  _KeyChip(
                    label: 'Paste',
                    onTap: () => _sendShortcut('KeyV', isMac),
                  ),
                  _KeyChip(label: 'Esc', onTap: () => _tapKey('Escape')),
                  _KeyChip(label: 'Tab', onTap: () => _tapKey('Tab')),
                  _KeyChip(label: '⌫', onTap: () => _tapKey('Backspace')),
                  _KeyChip(label: '↵', onTap: () => _tapKey('Enter')),
                  _KeyChip(label: '◀', onTap: () => _tapKey('ArrowLeft')),
                  _KeyChip(label: '▲', onTap: () => _tapKey('ArrowUp')),
                  _KeyChip(label: '▼', onTap: () => _tapKey('ArrowDown')),
                  _KeyChip(label: '▶', onTap: () => _tapKey('ArrowRight')),
                  _KeyChip(
                    label: 'R-Click',
                    onTap: () {
                      widget.controller.sendMouseButton(down: true, button: 2);
                      widget.controller.sendMouseButton(down: false, button: 2);
                    },
                  ),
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
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : const Color(0xFFE4E4E7),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
