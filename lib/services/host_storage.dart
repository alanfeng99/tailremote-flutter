import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/discovery_settings.dart';
import '../models/host_profile.dart';

/// Persists saved hosts, discovered peers cache, discovery settings, and theme
/// in local app preferences (`SharedPreferences`).
class HostStorage {
  HostStorage({SharedPreferences? preferences}) : _prefs = preferences;

  static const String _hostsKey = 'tailremote.hosts.v1';
  static const String _discoveredPeersKey = 'tailremote.discovered_peers.v1';
  static const String _discoverySettingsKey = 'tailremote.discovery_settings.v1';
  static const String _themeModeKey = 'tailremote.theme_mode.v1';

  SharedPreferences? _prefs;

  /// Clearly labeled interactive demo host (never mixed into real peer lists).
  static HostProfile demoHost() => const HostProfile(
        id: 'demo-studio-mac',
        name: 'Studio Mac (Demo)',
        address: 'studio-mac.tailnet.ts.net',
        port: 7443,
        useHttps: true,
        mode: ConnectionMode.tailscale,
        platform: HostPlatform.macos,
        source: HostSource.demo,
        online: true,
        tailRemoteReady: true,
        isDemo: true,
      );

  Future<SharedPreferences> _ensurePrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<List<HostProfile>> loadSavedHosts() async {
    final prefs = await _ensurePrefs();
    return _decodeHostList(prefs.getString(_hostsKey));
  }

  Future<void> saveSavedHosts(List<HostProfile> hosts) async {
    final prefs = await _ensurePrefs();
    final filtered = hosts.where((h) => !h.isDemo).toList();
    await prefs.setString(
      _hostsKey,
      jsonEncode(filtered.map((h) => h.toJson()).toList()),
    );
  }

  Future<List<HostProfile>> loadDiscoveredPeers() async {
    final prefs = await _ensurePrefs();
    return _decodeHostList(prefs.getString(_discoveredPeersKey));
  }

  Future<void> saveDiscoveredPeers(List<HostProfile> peers) async {
    final prefs = await _ensurePrefs();
    final filtered = peers.where((h) => !h.isDemo).toList();
    await prefs.setString(
      _discoveredPeersKey,
      jsonEncode(filtered.map((h) => h.toJson()).toList()),
    );
  }

  Future<DiscoverySettings> loadDiscoverySettings() async {
    final prefs = await _ensurePrefs();
    final raw = prefs.getString(_discoverySettingsKey);
    if (raw == null || raw.isEmpty) return const DiscoverySettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return DiscoverySettings.fromJson(decoded);
      }
    } catch (_) {
      // Ignore corrupt preferences and return defaults.
    }
    return const DiscoverySettings();
  }

  Future<void> saveDiscoverySettings(DiscoverySettings settings) async {
    final prefs = await _ensurePrefs();
    await prefs.setString(_discoverySettingsKey, jsonEncode(settings.toJson()));
  }

  Future<ThemeMode> loadThemeMode() async {
    final prefs = await _ensurePrefs();
    return switch (prefs.getString(_themeModeKey)) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => ThemeMode.system,
    };
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await _ensurePrefs();
    await prefs.setString(_themeModeKey, mode.name);
  }

  List<HostProfile> _decodeHostList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(HostProfile.fromJson)
            .where((h) => !h.isDemo && h.address.isNotEmpty)
            .toList();
      }
    } catch (_) {
      // Ignore corrupt list.
    }
    return const [];
  }
}
