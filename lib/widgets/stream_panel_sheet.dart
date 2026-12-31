import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../models/stream_prefs.dart';
import '../state/session_controller.dart';

/// Stream mode (`Maxxing` / `Data Saver`), target FPS (`30 / 60 / 120`),
/// Stats HUD, touch input mode, keyboard options, Ctrl+Alt+Del (SAS),
/// and live WebRTC/TailVision telemetry.
class StreamPanelSheet extends StatelessWidget {
  const StreamPanelSheet({super.key, required this.controller});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final prefs = controller.prefs;
        final stats = controller.stats;
        final isWindowsHost =
            (controller.hostStatus?.platform ?? controller.profile.platform) ==
                HostPlatform.windows;

        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Stream & Diagnostics',
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Stream Quality',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Maxxing'),
                      icon: Icon(Icons.bolt_rounded, size: 18),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('Data Saver'),
                      icon: Icon(Icons.eco_outlined, size: 18),
                    ),
                  ],
                  selected: {prefs.dataSaver},
                  onSelectionChanged: (set) => controller.setDataSaver(set.first),
                ),
                const SizedBox(height: 8),
                Text(
                  prefs.dataSaver
                      ? 'Caps stream to 30 fps / 1080p for cellular or weak Wi-Fi.'
                      : 'Full high-clarity resolution (up to 4K) with TailVision quality control.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.68),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Text(
                      'Frame Rate',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 30, label: Text('30')),
                        ButtonSegment(value: 60, label: Text('60')),
                        ButtonSegment(value: 120, label: Text('120')),
                      ],
                      selected: {prefs.dataSaver ? 30 : prefs.fps},
                      onSelectionChanged: (set) =>
                          controller.setTargetFps(set.first),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '60 fps gives the sharpest text on mobile; 120 fps prioritizes ultra-smooth motion.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.62),
                  ),
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Stats HUD'),
                  subtitle: const Text(
                    'Show live resolution, FPS, bitrate, and RTT overlay',
                  ),
                  value: prefs.showHud,
                  onChanged: controller.setShowHud,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Swap Ctrl / Cmd'),
                  subtitle: const Text(
                    'Remap Control and Command modifiers across OSes',
                  ),
                  value: prefs.swapCtrlCmd,
                  onChanged: controller.setSwapCtrlCmd,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      'Touch Mode',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    SegmentedButton<TouchInputMode>(
                      segments: const [
                        ButtonSegment(
                          value: TouchInputMode.trackpad,
                          label: Text('Trackpad'),
                        ),
                        ButtonSegment(
                          value: TouchInputMode.direct,
                          label: Text('Direct'),
                        ),
                      ],
                      selected: {prefs.touchMode},
                      onSelectionChanged: (set) =>
                          controller.setTouchMode(set.first),
                    ),
                  ],
                ),
                if (isWindowsHost) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () {
                      controller.sendCtrlAltDel();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
                    label: const Text('Send Ctrl + Alt + Del'),
                  ),
                ],
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 16),
                Text(
                  'Live Telemetry',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                _DiagRow(
                  label: 'Stream Video',
                  value: stats.width > 0
                      ? '${stats.width}×${stats.height} @ ${stats.fps.round()} fps · ${stats.codec}'
                      : '${stats.fps.round()} fps · ${stats.codec}',
                ),
                _DiagRow(label: 'Host Encoder', value: stats.encoderSummary),
                _DiagRow(label: 'Client Decoder', value: stats.decoderSummary),
                _DiagRow(
                  label: 'Connection',
                  value:
                      '${stats.formattedPath} · ${stats.rttMs.toStringAsFixed(1)} ms · ${stats.bitrateMbps.toStringAsFixed(1)} Mbps',
                ),
                _DiagRow(
                  label: 'Input Wire Frames',
                  value: '${controller.packetsSent} packets sent (SCTP 0x01–0x08)',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DiagRow extends StatelessWidget {
  const _DiagRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: scheme.onSurface.withValues(alpha: 0.62),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
