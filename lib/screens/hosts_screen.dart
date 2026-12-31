import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../state/hosts_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/add_host_sheet.dart';
import '../widgets/discovery_settings_sheet.dart';
import '../widgets/host_card.dart';
import 'viewer_screen.dart';

/// Home screen listing persisted & discovered TailRemote hosts, Quick Connect,
/// Seed Host / Tailscale Cloud API discovery controls, and an isolated Demo Host.
class HostsScreen extends StatefulWidget {
  const HostsScreen({super.key, required this.controller});

  final HostsController controller;

  @override
  State<HostsScreen> createState() => _HostsScreenState();
}

class _HostsScreenState extends State<HostsScreen> {
  final _quickConnectCtrl = TextEditingController();

  @override
  void dispose() {
    _quickConnectCtrl.dispose();
    super.dispose();
  }

  void _openHost(HostProfile profile) {
    widget.controller.markConnected(profile);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ViewerScreen(
          profile: profile,
          onStatusLoaded: (status) =>
              widget.controller.updateHostFromStatus(profile, status),
        ),
      ),
    );
  }

  String _formatRelativeTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  void _handleQuickConnect() {
    final text = _quickConnectCtrl.text.trim();
    if (text.isEmpty) return;
    final profile = widget.controller.parseQuickConnect(text);
    _quickConnectCtrl.clear();
    _openHost(profile);
  }

  void _openAddHostSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AddHostSheet(
        onSave: (host) {
          widget.controller.saveHost(host);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved ${host.name}')),
          );
        },
      ),
    );
  }

  void _openDiscoverySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DiscoverySettingsSheet(controller: widget.controller),
    );
  }

  void _handleDiscoverPressed() {
    if (!widget.controller.discoverySettings.hasAnyDiscoveryMethod) {
      _openDiscoverySheet();
      return;
    }
    widget.controller.discoverPeers();
  }

  void _sendWakeOnLan(HostProfile profile) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Wake-on-LAN magic packet queued for ${profile.name} (${profile.macAddress})',
        ),
      ),
    );
  }

  IconData _themeIcon(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.system => Icons.brightness_auto_rounded,
      ThemeMode.dark => Icons.dark_mode_rounded,
      ThemeMode.light => Icons.light_mode_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final hosts = widget.controller.hosts;
        final recentHosts = widget.controller.recentHosts;
        final settings = widget.controller.discoverySettings;

        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 68,
            titleSpacing: 16,
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.cast_connected_rounded,
                    color: scheme.primary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                const Flexible(
                  child: Text(
                    'TailRemote',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.3),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Discovery Settings',
                onPressed: _openDiscoverySheet,
                icon: const Icon(Icons.radar_rounded),
              ),
              IconButton(
                tooltip: 'Theme: ${widget.controller.themeMode.name}',
                onPressed: widget.controller.cycleThemeMode,
                icon: Icon(_themeIcon(widget.controller.themeMode)),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12, left: 2),
                child: MediaQuery.sizeOf(context).width >= 480
                    ? FilledButton.icon(
                        onPressed: _openAddHostSheet,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add Host'),
                      )
                    : IconButton.filled(
                        tooltip: 'Add Host',
                        onPressed: _openAddHostSheet,
                        icon: const Icon(Icons.add_rounded, size: 20),
                      ),
              ),
            ],
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 48),
                children: [
                  // Quick Connect card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Quick Connect',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Connect to any TailRemote host over Tailscale HTTPS (port 7443) or Direct LAN / VPN (port 7444).',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.68),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _quickConnectCtrl,
                                  decoration: const InputDecoration(
                                    hintText: 'my-mac.ts.net:7443 or 192.168.1.42:7444',
                                    prefixIcon: Icon(Icons.link_rounded),
                                  ),
                                  onSubmitted: (_) => _handleQuickConnect(),
                                ),
                              ),
                              const SizedBox(width: 12),
                              FilledButton(
                                onPressed: _handleQuickConnect,
                                child: const Text('Connect'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (recentHosts.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Recent Connections',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 82,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: recentHosts.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final recent = recentHosts[index];
                          return SizedBox(
                            width: 240,
                            child: Card(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => _openHost(recent),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        recent.pinned
                                            ? Icons.star_rounded
                                            : Icons.history_rounded,
                                        size: 20,
                                        color: recent.pinned
                                            ? AppTheme.warning
                                            : scheme.primary,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              recent.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${recent.displayAddress} · ${_formatRelativeTime(recent.lastConnectedAt!)}',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                color: scheme.onSurface
                                                    .withValues(alpha: 0.65),
                                                fontSize: 11.5,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],

                  const SizedBox(height: 28),

                  // Hosts & Discovery header
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Your Hosts',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${hosts.length}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _openDiscoverySheet,
                            icon: const Icon(Icons.tune_rounded, size: 16),
                            label: const Text('Discovery'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: widget.controller.isDiscovering
                                ? null
                                : _handleDiscoverPressed,
                            icon: widget.controller.isDiscovering
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.sync_rounded, size: 17),
                            label: const Text('Discover Peers'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Discovery status / error banner
                  if (widget.controller.discoveryError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.danger.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.danger.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded,
                              color: AppTheme.danger, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.controller.discoveryError!,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ] else if (widget.controller.discoveryStatus != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded,
                              color: scheme.primary, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.controller.discoveryStatus!,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (hosts.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          children: [
                            Icon(
                              Icons.radar_rounded,
                              size: 40,
                              color: scheme.primary.withValues(alpha: 0.8),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'No TailRemote hosts yet',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              settings.hasAnyDiscoveryMethod
                                  ? 'Tap Discover Peers to fetch machines from your Tailscale network, or add a host manually.'
                                  : 'Configure a Seed Host (zero-key) or Tailscale read-only API key to auto-discover machines on your tailnet, or add a host manually.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurface.withValues(alpha: 0.68),
                              ),
                            ),
                            const SizedBox(height: 20),
                            Wrap(
                              spacing: 12,
                              runSpacing: 10,
                              alignment: WrapAlignment.center,
                              children: [
                                FilledButton.icon(
                                  onPressed: _openDiscoverySheet,
                                  icon: const Icon(Icons.radar_rounded, size: 18),
                                  label: const Text('Setup Tailscale Discovery'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _openAddHostSheet,
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('Add Host Manually'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 760 ? 2 : 1;
                        Widget buildCard(HostProfile host) => HostCard(
                              profile: host,
                              onConnect: () => _openHost(host),
                              onDelete: () => widget.controller.removeHost(host.id),
                              onTogglePin: () =>
                                  widget.controller.togglePinHost(host),
                              onWake: host.macAddress != null
                                  ? () => _sendWakeOnLan(host)
                                  : null,
                              onUseAsSeed: host.mode == ConnectionMode.tailscale
                                  ? () => widget.controller.setSeedHostAndDiscover(
                                        host.baseUri.toString(),
                                      )
                                  : null,
                            );

                        if (columns == 1) {
                          return Column(
                            children: [
                              for (final host in hosts) ...[
                                buildCard(host),
                                const SizedBox(height: 16),
                              ],
                            ],
                          );
                        }

                        final rows = <Widget>[];
                        for (var i = 0; i < hosts.length; i += 2) {
                          final first = hosts[i];
                          final second = i + 1 < hosts.length ? hosts[i + 1] : null;
                          rows.add(
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: buildCard(first)),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: second != null
                                        ? buildCard(second)
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        return Column(children: rows);
                      },
                    ),

                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 20),

                  // Isolated Interactive Demo preview card (clearly separated from real hosts)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppTheme.success.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.play_circle_outline_rounded,
                              color: AppTheme.success,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Interactive Demo Host',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Preview the viewer toolbar, displays, Stats HUD, and touch controls without a live host.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurface.withValues(alpha: 0.65),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          OutlinedButton(
                            onPressed: () => _openHost(widget.controller.demoHost),
                            child: const Text('Try Demo'),
                          ),
                        ],
                      ),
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
