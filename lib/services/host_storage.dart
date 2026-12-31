import '../models/host_profile.dart';

/// Default saved host profiles including the interactive Demo Host.
class HostStorage {
  HostStorage({List<HostProfile>? initialHosts})
      : _hosts = List<HostProfile>.from(initialHosts ?? defaultHosts());

  final List<HostProfile> _hosts;

  static List<HostProfile> defaultHosts() => [
        HostProfile(
          id: 'demo-studio-mac',
          name: 'Studio Mac (Demo)',
          address: 'studio-mac.tailnet.ts.net',
          port: 7443,
          useHttps: true,
          mode: ConnectionMode.tailscale,
          platform: HostPlatform.macos,
          lastConnectedAt: DateTime.now().subtract(const Duration(minutes: 4)),
          isDemo: true,
        ),
        const HostProfile(
          id: 'sample-workstation-win',
          name: 'Workstation PC',
          address: 'workstation.tailnet.ts.net',
          port: 7443,
          useHttps: true,
          mode: ConnectionMode.tailscale,
          platform: HostPlatform.windows,
          macAddress: 'A4:BB:6D:91:2C:10',
        ),
        const HostProfile(
          id: 'sample-linux-lan',
          name: 'Dev Box (LAN)',
          address: '192.168.1.42',
          port: 7444,
          useHttps: false,
          mode: ConnectionMode.directLan,
          platform: HostPlatform.linux,
        ),
      ];

  List<HostProfile> loadHosts() => List.unmodifiable(_hosts);

  void upsertHost(HostProfile host) {
    final index = _hosts.indexWhere((h) => h.id == host.id);
    if (index >= 0) {
      _hosts[index] = host;
    } else {
      _hosts.insert(0, host);
    }
  }

  void deleteHost(String id) {
    _hosts.removeWhere((h) => h.id == id);
  }
}
