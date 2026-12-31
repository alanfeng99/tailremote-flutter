import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/discovery_settings.dart';
import '../models/host_profile.dart';
import '../models/host_status.dart';
import '../services/host_storage.dart';
import '../services/peer_discovery_service.dart';

/// Manages persisted TailRemote hosts, Seed Host & Tailscale Cloud API peer
/// discovery, quick-connect URL parsing, and app theme mode.
class HostsController extends ChangeNotifier {
  HostsController({
    HostStorage? storage,
    PeerDiscoveryService? discoveryService,
    bool autoLoad = true,
  })  : _storage = storage ?? HostStorage(),
        _discovery = discoveryService ?? PeerDiscoveryService() {
    if (autoLoad) {
      unawaited(initialize());
    }
  }

  final HostStorage _storage;
  final PeerDiscoveryService _discovery;

  List<HostProfile> _savedHosts = const [];
  List<HostProfile> _discoveredPeers = const [];
  DiscoverySettings _discoverySettings = const DiscoverySettings();
  ThemeMode _themeMode = ThemeMode.system;
  bool _initialized = false;
  bool _isDiscovering = false;
  String? _discoveryStatus;
  String? _discoveryError;
  bool _disposed = false;

  /// Merged, deduplicated real hosts (manual saved + discovered peers).
  List<HostProfile> get hosts =>
      PeerDiscoveryService.mergeHostLists(_savedHosts, _discoveredPeers);

  /// Recently connected hosts sorted most-recent-first for one-tap reconnect.
  List<HostProfile> get recentHosts {
    final list = hosts.where((h) => h.lastConnectedAt != null).toList();
    list.sort((a, b) => b.lastConnectedAt!.compareTo(a.lastConnectedAt!));
    return list;
  }

  /// Pinned/favorite hosts.
  List<HostProfile> get pinnedHosts =>
      hosts.where((h) => h.pinned).toList();

  List<HostProfile> get savedHosts => List.unmodifiable(_savedHosts);
  List<HostProfile> get discoveredPeers => List.unmodifiable(_discoveredPeers);
  HostProfile get demoHost => HostStorage.demoHost();
  DiscoverySettings get discoverySettings => _discoverySettings;
  ThemeMode get themeMode => _themeMode;
  bool get initialized => _initialized;
  bool get isDiscovering => _isDiscovering;
  String? get discoveryStatus => _discoveryStatus;
  String? get discoveryError => _discoveryError;

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  /// Loads persisted saved hosts, cached discovered peers, discovery settings, and theme.
  Future<void> initialize() async {
    try {
      final results = await Future.wait([
        _storage.loadSavedHosts(),
        _storage.loadDiscoveredPeers(),
        _storage.loadDiscoverySettings(),
        _storage.loadThemeMode(),
      ]);
      if (_disposed) return;
      _savedHosts = results[0] as List<HostProfile>;
      _discoveredPeers = results[1] as List<HostProfile>;
      _discoverySettings = results[2] as DiscoverySettings;
      _themeMode = results[3] as ThemeMode;
    } finally {
      _initialized = true;
      _safeNotify();
    }
  }

  void cycleThemeMode() {
    final next = switch (_themeMode) {
      ThemeMode.system => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.light => ThemeMode.system,
    };
    setThemeMode(next);
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _safeNotify();
    unawaited(_storage.saveThemeMode(mode));
  }

  Future<void> saveHost(HostProfile host) async {
    if (host.isDemo) return;
    final next = List<HostProfile>.from(_savedHosts);
    final idx = next.indexWhere(
      (h) => h.id == host.id || h.dedupeKey == host.dedupeKey,
    );
    if (idx >= 0) {
      next[idx] = host;
    } else {
      next.insert(0, host);
    }
    _savedHosts = next;
    _safeNotify();
    await _storage.saveSavedHosts(_savedHosts);
  }

  Future<void> removeHost(String id) async {
    final target = hosts.where((h) => h.id == id).firstOrNull;
    final targetKey = target?.dedupeKey;
    _savedHosts = _savedHosts
        .where((h) => h.id != id && (targetKey == null || h.dedupeKey != targetKey))
        .toList();
    _discoveredPeers = _discoveredPeers
        .where((h) => h.id != id && (targetKey == null || h.dedupeKey != targetKey))
        .toList();
    _safeNotify();
    await Future.wait([
      _storage.saveSavedHosts(_savedHosts),
      _storage.saveDiscoveredPeers(_discoveredPeers),
    ]);
  }

  Future<void> markConnected(HostProfile profile) async {
    if (profile.isDemo) return;
    final existing = hosts
        .where((h) => h.id == profile.id || h.dedupeKey == profile.dedupeKey)
        .firstOrNull;
    final updated = (existing ?? profile).copyWith(
      lastConnectedAt: DateTime.now(),
    );
    await saveHost(updated);
  }

  Future<void> updateHostFromStatus(
    HostProfile profile,
    HostStatus status,
  ) async {
    if (profile.isDemo) return;
    final existing = hosts
        .where((h) => h.id == profile.id || h.dedupeKey == profile.dedupeKey)
        .firstOrNull;
    final base = existing ?? profile;
    final updated = base.copyWith(
      name: status.name.isNotEmpty ? status.name : base.name,
      platform: status.platform != HostPlatform.unknown
          ? status.platform
          : base.platform,
      online: true,
      tailRemoteReady: true,
      lastConnectedAt: DateTime.now(),
    );
    await saveHost(updated);
  }

  Future<void> togglePinHost(HostProfile profile) async {
    if (profile.isDemo) return;
    final existing = hosts
        .where((h) => h.id == profile.id || h.dedupeKey == profile.dedupeKey)
        .firstOrNull;
    final base = existing ?? profile;
    await saveHost(base.copyWith(pinned: !base.pinned));
  }

  Future<void> updateDiscoverySettings(DiscoverySettings settings) async {
    _discoverySettings = settings;
    _discoveryError = null;
    _safeNotify();
    await _storage.saveDiscoverySettings(_discoverySettings);
  }

  Future<void> setSeedHostAndDiscover(String seedUrl) async {
    await updateDiscoverySettings(
      _discoverySettings.copyWith(seedHostUrl: seedUrl.trim()),
    );
    await discoverPeers(useSeed: true, useCloudApi: false);
  }

  /// Runs configured peer discovery (Seed Host `/api/peers` and/or Tailscale Cloud API),
  /// merges & deduplicates results, and persists the discovered peers cache.
  Future<void> discoverPeers({
    bool useSeed = true,
    bool useCloudApi = true,
    bool probeDevices = true,
  }) async {
    if (_isDiscovering) return;

    final runSeed = useSeed && _discoverySettings.hasSeedHost;
    final runCloud = useCloudApi && _discoverySettings.hasTailscaleApi;

    if (!runSeed && !runCloud) {
      _discoveryError =
          'Configure a Seed Host or Tailscale API key in Discovery Settings first.';
      _discoveryStatus = null;
      _safeNotify();
      return;
    }

    _isDiscovering = true;
    _discoveryError = null;
    _discoveryStatus = runSeed && runCloud
        ? 'Discovering peers via Seed Host & Tailscale API…'
        : runSeed
            ? 'Querying Seed Host /api/peers…'
            : 'Querying Tailscale Cloud API…';
    _safeNotify();

    final collected = <HostProfile>[];
    final errors = <String>[];
    var seedCount = 0;
    var cloudCount = 0;

    if (runSeed) {
      try {
        final seedPeers = await _discovery.discoverFromSeedHost(
          _discoverySettings.seedHostUrl,
          probeDevices: probeDevices,
        );
        seedCount = seedPeers.length;
        collected.addAll(seedPeers);
      } on DiscoveryException catch (e) {
        errors.add(e.message);
      } catch (e) {
        errors.add('Seed Host discovery failed: $e');
      }
    }

    if (runCloud) {
      try {
        final cloudPeers = await _discovery.discoverFromTailscaleApi(
          apiKey: _discoverySettings.tailscaleApiKey,
          tailnet: _discoverySettings.effectiveTailnet,
          probeDevices: probeDevices,
        );
        cloudCount = cloudPeers.length;
        collected.addAll(cloudPeers);
      } on DiscoveryException catch (e) {
        errors.add(e.message);
      } catch (_) {
        errors.add('Tailscale API discovery failed.');
      }
    }

    if (_disposed) return;

    if (collected.isNotEmpty) {
      _discoveredPeers = PeerDiscoveryService.mergeHostLists(
        const [],
        collected,
      );
      _discoverySettings = _discoverySettings.copyWith(
        lastDiscoveryAt: DateTime.now(),
      );
      await Future.wait([
        _storage.saveDiscoveredPeers(_discoveredPeers),
        _storage.saveDiscoverySettings(_discoverySettings),
      ]);
    }

    _isDiscovering = false;
    if (errors.isNotEmpty && collected.isEmpty) {
      _discoveryError = errors.join(' ');
      _discoveryStatus = null;
    } else {
      final parts = <String>[];
      if (runSeed) parts.add('$seedCount via Seed Host');
      if (runCloud) parts.add('$cloudCount via Tailscale API');
      final total = _discoveredPeers.length;
      _discoveryStatus = total == 0
          ? 'Discovery finished — no desktop peers found.'
          : 'Found $total peer${total == 1 ? "" : "s"} (${parts.join(", ")}).';
      _discoveryError = errors.isNotEmpty ? errors.join(' ') : null;
    }
    _safeNotify();
  }

  /// Parses a user-entered quick-connect string such as:
  /// - `https://my-mac.ts.net:7443`
  /// - `my-mac.ts.net`
  /// - `192.168.1.42:7444`
  HostProfile parseQuickConnect(String rawInput) {
    final trimmed = rawInput.trim();
    final hasScheme =
        trimmed.startsWith('http://') || trimmed.startsWith('https://');
    final uri = Uri.tryParse(hasScheme ? trimmed : 'https://$trimmed');
    var host = (uri?.host.isNotEmpty == true ? uri!.host : trimmed);
    while (host.endsWith('.')) {
      host = host.substring(0, host.length - 1);
    }
    final isTailscale = host.endsWith('.ts.net') ||
        host.startsWith('100.');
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
      source: HostSource.manual,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _discovery.dispose();
    super.dispose();
  }
}
