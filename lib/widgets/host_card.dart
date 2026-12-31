import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../theme/app_theme.dart';

/// Spacious host card displaying OS, Tailscale/LAN mode badge, live online &
/// TailRemote status, discovery source, latency, and actions.
class HostCard extends StatelessWidget {
  const HostCard({
    super.key,
    required this.profile,
    required this.onConnect,
    required this.onDelete,
    this.onTogglePin,
    this.onWake,
    this.onUseAsSeed,
  });

  final HostProfile profile;
  final VoidCallback onConnect;
  final VoidCallback onDelete;
  final VoidCallback? onTogglePin;
  final VoidCallback? onWake;
  final VoidCallback? onUseAsSeed;

  IconData _platformIcon(HostPlatform platform) {
    return switch (platform) {
      HostPlatform.macos => Icons.laptop_mac_rounded,
      HostPlatform.windows => Icons.desktop_windows_rounded,
      HostPlatform.linux => Icons.terminal_rounded,
      HostPlatform.unknown => Icons.computer_rounded,
    };
  }

  String? _sourceLabel(HostSource source) {
    return switch (source) {
      HostSource.seedPeer => 'Seed Peer',
      HostSource.tailscaleApi => 'Tailscale API',
      HostSource.demo => 'Interactive Demo',
      HostSource.manual => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isTailscale = profile.mode == ConnectionMode.tailscale;
    final sourceLabel = _sourceLabel(profile.source);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onConnect,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: scheme.outline),
                        ),
                        child: Icon(
                          _platformIcon(profile.platform),
                          size: 22,
                          color: scheme.primary,
                        ),
                      ),
                      if (profile.online != null)
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: profile.online!
                                  ? AppTheme.success
                                  : scheme.onSurface.withValues(alpha: 0.35),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.cardColor,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                profile.name,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (profile.tailRemoteReady && !profile.isDemo) ...[
                              const SizedBox(width: 8),
                              const _Pill(
                                label: 'TailRemote',
                                color: AppTheme.success,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          profile.tailscaleIp != null &&
                                  profile.tailscaleIp != profile.normalizedHost
                              ? '${profile.displayAddress} · ${profile.tailscaleIp}'
                              : profile.displayAddress,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.65),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (!profile.isDemo && onTogglePin != null)
                    IconButton(
                      tooltip: profile.pinned ? 'Unpin host' : 'Save & pin host',
                      onPressed: onTogglePin,
                      icon: Icon(
                        profile.pinned
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: profile.pinned
                            ? AppTheme.warning
                            : scheme.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  if (!profile.isDemo)
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        color: scheme.onSurface.withValues(alpha: 0.7),
                      ),
                      onSelected: (value) {
                        if (value == 'seed' && onUseAsSeed != null) {
                          onUseAsSeed!();
                        }
                        if (value == 'wake' && onWake != null) onWake!();
                        if (value == 'delete') onDelete();
                      },
                      itemBuilder: (context) => [
                        if (isTailscale && onUseAsSeed != null)
                          const PopupMenuItem(
                            value: 'seed',
                            child: Row(
                              children: [
                                Icon(Icons.radar_rounded, size: 18),
                                SizedBox(width: 10),
                                Text('Use as Seed Host'),
                              ],
                            ),
                          ),
                        if (profile.macAddress != null &&
                            profile.macAddress!.isNotEmpty)
                          const PopupMenuItem(
                            value: 'wake',
                            child: Row(
                              children: [
                                Icon(Icons.power_settings_new_rounded, size: 18),
                                SizedBox(width: 10),
                                Text('Wake-on-LAN'),
                              ],
                            ),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded,
                                  size: 18, color: AppTheme.danger),
                              SizedBox(width: 10),
                              Text('Remove host',
                                  style: TextStyle(color: AppTheme.danger)),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Pill(
                    label: isTailscale
                        ? 'Tailscale · ${profile.port}'
                        : 'Direct LAN · ${profile.port}',
                    color: isTailscale ? scheme.primary : AppTheme.warning,
                  ),
                  _Pill(
                    label: profile.platform.label,
                    color: scheme.onSurface.withValues(alpha: 0.6),
                    subtle: true,
                  ),
                  if (sourceLabel != null)
                    _Pill(
                      label: sourceLabel,
                      color: profile.isDemo
                          ? AppTheme.success
                          : scheme.secondary,
                      subtle: !profile.isDemo,
                    ),
                  if (profile.latencyMs != null)
                    _Pill(
                      label: '${profile.latencyMs} ms',
                      color: AppTheme.success,
                      subtle: true,
                    ),
                  if (profile.macAddress != null &&
                      profile.macAddress!.isNotEmpty)
                    _Pill(
                      label: 'WoL Ready',
                      color: scheme.secondary,
                      subtle: true,
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (profile.macAddress != null &&
                      profile.macAddress!.isNotEmpty &&
                      onWake != null) ...[
                    OutlinedButton.icon(
                      onPressed: onWake,
                      icon: const Icon(Icons.bolt_rounded, size: 16),
                      label: const Text('Wake'),
                    ),
                    const SizedBox(width: 10),
                  ],
                  FilledButton.icon(
                    onPressed: onConnect,
                    icon: const Icon(Icons.cast_connected_rounded, size: 17),
                    label: const Text('Connect'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.color,
    this.subtle = false,
  });

  final String label;
  final Color color;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: subtle
            ? scheme.surfaceContainerHighest
            : color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: subtle ? scheme.outline : color.withValues(alpha: 0.35),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: subtle ? scheme.onSurface.withValues(alpha: 0.78) : color,
        ),
      ),
    );
  }
}
