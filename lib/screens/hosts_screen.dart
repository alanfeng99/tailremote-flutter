import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../state/hosts_controller.dart';
import '../widgets/add_host_sheet.dart';
import '../widgets/host_card.dart';
import 'viewer_screen.dart';

/// Home screen listing saved TailRemote hosts, quick-connect URL bar,
/// and theme switcher with generous breathing room.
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
    widget.controller.markConnected(profile.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ViewerScreen(profile: profile),
      ),
    );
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

        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 72,
            titleSpacing: 24,
            title: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.cast_connected_rounded,
                    color: scheme.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'TailRemote',
                  style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.3),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Theme: ${widget.controller.themeMode.name}',
                onPressed: widget.controller.cycleThemeMode,
                icon: Icon(_themeIcon(widget.controller.themeMode)),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(right: 20),
                child: FilledButton.icon(
                  onPressed: _openAddHostSheet,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Host'),
                ),
              ),
            ],
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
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
                                    hintText: 'https://my-mac.ts.net:7443 or 192.168.1.42:7444',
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
                  const SizedBox(height: 32),
                  Row(
                    children: [
                      Text(
                        'Saved Hosts',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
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
                  const SizedBox(height: 16),
                  if (hosts.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(36),
                        child: Column(
                          children: [
                            Icon(
                              Icons.devices_rounded,
                              size: 40,
                              color: scheme.onSurface.withValues(alpha: 0.45),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No saved hosts yet',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Add a Tailscale or Direct LAN host to start streaming.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurface.withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 760 ? 2 : 1;
                        if (columns == 1) {
                          return Column(
                            children: [
                              for (final host in hosts) ...[
                                HostCard(
                                  profile: host,
                                  onConnect: () => _openHost(host),
                                  onDelete: () => widget.controller.removeHost(host.id),
                                  onWake: host.macAddress != null
                                      ? () => _sendWakeOnLan(host)
                                      : null,
                                ),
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
                                  Expanded(
                                    child: HostCard(
                                      profile: first,
                                      onConnect: () => _openHost(first),
                                      onDelete: () => widget.controller.removeHost(first.id),
                                      onWake: first.macAddress != null
                                          ? () => _sendWakeOnLan(first)
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: second != null
                                        ? HostCard(
                                            profile: second,
                                            onConnect: () => _openHost(second),
                                            onDelete: () =>
                                                widget.controller.removeHost(second.id),
                                            onWake: second.macAddress != null
                                                ? () => _sendWakeOnLan(second)
                                                : null,
                                          )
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
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
