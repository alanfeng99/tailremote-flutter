import 'package:material_ui/material_ui.dart';

import '../models/discovery_settings.dart';
import '../models/host_profile.dart';
import '../state/hosts_controller.dart';

/// Modal sheet for configuring both Seed Host (`GET /api/peers`) and
/// Tailscale Cloud REST API (`GET /api/v2/tailnet/{tailnet}/devices`) discovery.
class DiscoverySettingsSheet extends StatefulWidget {
  const DiscoverySettingsSheet({super.key, required this.controller});

  final HostsController controller;

  @override
  State<DiscoverySettingsSheet> createState() => _DiscoverySettingsSheetState();
}

class _DiscoverySettingsSheetState extends State<DiscoverySettingsSheet> {
  late final TextEditingController _seedCtrl;
  late final TextEditingController _tailnetCtrl;
  late final TextEditingController _apiKeyCtrl;
  bool _obscureKey = true;

  @override
  void initState() {
    super.initState();
    final settings = widget.controller.discoverySettings;
    _seedCtrl = TextEditingController(text: settings.seedHostUrl);
    _tailnetCtrl = TextEditingController(text: settings.tailnet);
    _apiKeyCtrl = TextEditingController(text: settings.tailscaleApiKey);
  }

  @override
  void dispose() {
    _seedCtrl.dispose();
    _tailnetCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  DiscoverySettings _buildSettings() {
    return widget.controller.discoverySettings.copyWith(
      seedHostUrl: _seedCtrl.text.trim(),
      tailnet: _tailnetCtrl.text.trim().isEmpty ? '-' : _tailnetCtrl.text.trim(),
      tailscaleApiKey: _apiKeyCtrl.text.trim(),
    );
  }

  Future<void> _saveAndDiscover({
    required bool useSeed,
    required bool useCloudApi,
  }) async {
    await widget.controller.updateDiscoverySettings(_buildSettings());
    if (mounted) Navigator.of(context).pop();
    await widget.controller.discoverPeers(
      useSeed: useSeed,
      useCloudApi: useCloudApi,
    );
  }

  Future<void> _saveOnly() async {
    await widget.controller.updateDiscoverySettings(_buildSettings());
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final tailscaleSaved = widget.controller.hosts
        .where((h) => h.mode == ConnectionMode.tailscale && !h.isDemo)
        .toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 28 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Tailscale Peer Discovery',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Android apps cannot read the Tailscale VPN sandbox directly. Use a Seed Host (zero-key) or a read-only Tailscale API key to auto-discover machines on your tailnet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 22),

            // Section 1: Seed Host Discovery
            Row(
              children: [
                Icon(Icons.hub_outlined, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Seed Host Discovery (Zero-Key)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Enter any reachable TailRemote host on your tailnet. TailRemote will query GET /api/peers on port 7443 to discover all other machines.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _seedCtrl,
              decoration: const InputDecoration(
                labelText: 'Seed Host (hostname, IP, or URL)',
                hintText: 'my-mac.tailnet.ts.net',
                prefixIcon: Icon(Icons.dns_outlined),
              ),
            ),
            if (tailscaleSaved.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final host in tailscaleSaved.take(4))
                    ActionChip(
                      label: Text('Use ${host.name}'),
                      onPressed: () {
                        setState(() {
                          _seedCtrl.text = host.baseUri.toString();
                        });
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () =>
                    _saveAndDiscover(useSeed: true, useCloudApi: false),
                icon: const Icon(Icons.radar_rounded, size: 17),
                label: const Text('Discover via Seed Host'),
              ),
            ),

            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 20),

            // Section 2: Tailscale Cloud REST API
            Row(
              children: [
                Icon(Icons.cloud_outlined, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Tailscale Cloud REST API (Optional)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Stored locally on this device only and never logged. Create a read-only API key in Tailscale Admin Console → Settings → Keys.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tailnetCtrl,
              decoration: const InputDecoration(
                labelText: 'Tailnet',
                hintText: '- (default for your token)',
                prefixIcon: Icon(Icons.vpn_lock_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _apiKeyCtrl,
              obscureText: _obscureKey,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Tailscale API Key (read-only)',
                hintText: 'tskey-api-…',
                prefixIcon: const Icon(Icons.key_rounded),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_apiKeyCtrl.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear API key',
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () => setState(() => _apiKeyCtrl.clear()),
                      ),
                    IconButton(
                      tooltip: _obscureKey ? 'Show key' : 'Hide key',
                      icon: Icon(
                        _obscureKey
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      onPressed: () =>
                          setState(() => _obscureKey = !_obscureKey),
                    ),
                  ],
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () =>
                    _saveAndDiscover(useSeed: false, useCloudApi: true),
                icon: const Icon(Icons.cloud_sync_outlined, size: 17),
                label: const Text('Discover via Tailscale API'),
              ),
            ),

            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saveOnly,
                    child: const Text('Save Only'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: () =>
                        _saveAndDiscover(useSeed: true, useCloudApi: true),
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: const Text('Save & Discover'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
