import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../services/host_storage.dart';

/// Manages saved TailRemote hosts, quick-connect URL parsing, and app theme mode.
class HostsController extends ChangeNotifier {
  HostsController({HostStorage? storage})
      : _storage = storage ?? HostStorage() {
    _hosts = _storage.loadHosts();
  }

  final HostStorage _storage;
  late List<HostProfile> _hosts;
  ThemeMode _themeMode = ThemeMode.system;

  List<HostProfile> get hosts => _hosts;
  ThemeMode get themeMode => _themeMode;

  void cycleThemeMode() {
    _themeMode = switch (_themeMode) {
      ThemeMode.system => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.light => ThemeMode.system,
    };
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  void saveHost(HostProfile host) {
    _storage.upsertHost(host);
    _hosts = _storage.loadHosts();
    notifyListeners();
  }

  void removeHost(String id) {
    _storage.deleteHost(id);
    _hosts = _storage.loadHosts();
    notifyListeners();
  }

  void markConnected(String id) {
    final index = _hosts.indexWhere((h) => h.id == id);
    if (index < 0) return;
    final updated = _hosts[index].copyWith(lastConnectedAt: DateTime.now());
    _storage.upsertHost(updated);
    _hosts = _storage.loadHosts();
    notifyListeners();
  }

  /// Parses a user-entered quick-connect string such as:
  /// - `https://my-mac.ts.net:7443`
  /// - `my-mac.ts.net`
  /// - `192.168.1.42:7444`
  HostProfile parseQuickConnect(String rawInput) {
    final trimmed = rawInput.trim();
    final hasScheme = trimmed.startsWith('http://') || trimmed.startsWith('https://');
    final uri = Uri.tryParse(hasScheme ? trimmed : 'https://$trimmed');
    final host = (uri?.host.isNotEmpty == true ? uri!.host : trimmed);
    final isTailscale = host.endsWith('.ts.net');
    final port = uri != null && uri.hasPort
        ? uri.port
        : (isTailscale ? 7443 : 7444);
    final useHttps = hasScheme ? uri?.scheme == 'https' : isTailscale;

    return HostProfile(
      id: 'quick-${DateTime.now().millisecondsSinceEpoch}',
      name: host.split('.').first,
      address: host,
      port: port,
      useHttps: useHttps,
      mode: isTailscale ? ConnectionMode.tailscale : ConnectionMode.directLan,
      platform: HostPlatform.unknown,
    );
  }
}
