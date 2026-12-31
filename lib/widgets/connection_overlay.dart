import 'package:material_ui/material_ui.dart';

import '../state/session_controller.dart';
import '../theme/app_theme.dart';

/// Full-viewport overlay card for connecting, Direct Network 6-character auth
/// + parallel one-tap host approval, remote lock screen unlock, and errors.
class ConnectionOverlay extends StatefulWidget {
  const ConnectionOverlay({
    super.key,
    required this.controller,
    required this.onBack,
  });

  final SessionController controller;
  final VoidCallback onBack;

  @override
  State<ConnectionOverlay> createState() => _ConnectionOverlayState();
}

class _ConnectionOverlayState extends State<ConnectionOverlay> {
  final _codeCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  @override
  void dispose() {
    _codeCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      color: const Color(0xE609090B),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.cast_connected_rounded, color: scheme.primary, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      'TailRemote',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                if (c.phase == ConnectionPhase.connecting) ...[
                  const SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(strokeWidth: 2.8),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    c.statusMessage ?? 'Connecting…',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall,
                  ),
                ],
                if (c.phase == ConnectionPhase.authRequired) ...[
                  Icon(Icons.verified_user_outlined, size: 36, color: scheme.primary),
                  const SizedBox(height: 14),
                  Text(
                    'Approve on ${c.profile.name} or enter code',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (c.pairingPending) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Waiting for one-tap host approval…',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.accentLight,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  TextField(
                    controller: _codeCtrl,
                    maxLength: 6,
                    textCapitalization: TextCapitalization.characters,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      letterSpacing: 6,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: const InputDecoration(
                      hintText: '6-CHAR',
                      counterText: '',
                    ),
                    onSubmitted: (value) {
                      if (value.trim().length == 6) {
                        c.submitAuthCode(value);
                      }
                    },
                  ),
                  if (c.errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      c.errorMessage!,
                      style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: c.authSubmitting
                          ? null
                          : () => c.submitAuthCode(_codeCtrl.text),
                      child: Text(c.authSubmitting ? 'Verifying…' : 'Pair Device'),
                    ),
                  ),
                ],
                if (c.phase == ConnectionPhase.sessionLocked) ...[
                  Icon(Icons.lock_outline_rounded, size: 36, color: AppTheme.warning),
                  const SizedBox(height: 14),
                  Text(
                    c.statusMessage ?? 'Remote desktop is locked',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _passwordCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Host password',
                    ),
                    onSubmitted: c.submitUnlockPassword,
                  ),
                  if (c.errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      c.errorMessage!,
                      style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: c.unlockSubmitting
                          ? null
                          : () => c.submitUnlockPassword(_passwordCtrl.text),
                      child: Text(c.unlockSubmitting ? 'Unlocking…' : 'Unlock'),
                    ),
                  ),
                ],
                if (c.phase == ConnectionPhase.error) ...[
                  const Icon(Icons.error_outline_rounded, size: 36, color: AppTheme.danger),
                  const SizedBox(height: 14),
                  Text(
                    'Connection failed',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    c.errorMessage ?? 'Unable to connect to host.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.72),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton(
                        onPressed: widget.onBack,
                        child: const Text('Back'),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: c.connect,
                        child: const Text('Reconnect'),
                      ),
                    ],
                  ),
                ],
                if (c.phase != ConnectionPhase.error) ...[
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: widget.onBack,
                    child: const Text('Cancel'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
