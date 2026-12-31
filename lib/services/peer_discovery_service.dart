import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/host_profile.dart';
import 'magic_dns_http_client.dart';

class DiscoveryException implements Exception {
  const DiscoveryException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class DeviceProbeResult {
  const DeviceProbeResult({
    required this.isTailRemote,
    this.name,
    this.viewing = false,
    this.latencyMs,
    this.macAddress,
  });

  final bool isTailRemote;
  final String? name;
  final bool viewing;
  final int? latencyMs;
  final String? macAddress;
}

/// Discovers TailRemote peers via:
/// 1. Seed Host `GET /api/peers` (zero-key Tailnet discovery), and
/// 2. Tailscale Cloud REST API `GET /api/v2/tailnet/{tailnet}/devices`.
///
/// Also probes `/api/device` to confirm TailRemote availability & latency.
class PeerDiscoveryService {
  PeerDiscoveryService({
    http.Client? httpClient,
    this.requestTimeout = const Duration(seconds: 6),
    this.probeTimeout = const Duration(milliseconds: 1800),
  }) : _http = httpClient ?? createMagicDnsHttpClient();

  final http.Client _http;
  final Duration requestTimeout;
  final Duration probeTimeout;

  /// Normalizes a user-entered seed host (hostname, IP, host:port, or full URL)
  /// to a canonical URI, defaulting to `https://` and port `7443`.
  static Uri normalizeSeedUri(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const DiscoveryException('Enter a seed host address first.');
    }
    final hasScheme =
        trimmed.startsWith('http://') || trimmed.startsWith('https://');
    final parsed = Uri.tryParse(hasScheme ? trimmed : 'https://$trimmed');
    if (parsed == null || parsed.host.isEmpty) {
      throw DiscoveryException('Invalid seed host address: "$trimmed".');
    }
    var cleanHost = parsed.host;
    while (cleanHost.endsWith('.')) {
      cleanHost = cleanHost.substring(0, cleanHost.length - 1);
    }
    final port = parsed.hasPort
        ? parsed.port
        : (parsed.scheme == 'http' ? 7444 : 7443);
    return Uri(
      scheme: hasScheme ? parsed.scheme : 'https',
      host: cleanHost,
      port: port,
    );
  }

  /// Parses the JSON array returned by a TailRemote host's `GET /api/peers`.
  static List<HostProfile> parseSeedPeersJson(String body) {
    final decoded = jsonDecode(body);
    final List<dynamic> list;
    if (decoded is List) {
      list = decoded;
    } else if (decoded is Map<String, dynamic> && decoded['peers'] is List) {
      list = decoded['peers'] as List<dynamic>;
    } else {
      throw const DiscoveryException('Unexpected /api/peers response format.');
    }

    final peers = <HostProfile>[];
    for (final entry in list) {
      if (entry is! Map<String, dynamic>) continue;
      final rawUrl = (entry['url'] ?? '').toString().trim();
      var dns = (entry['dns'] ?? '').toString().trim();
      while (dns.endsWith('.')) {
        dns = dns.substring(0, dns.length - 1);
      }

      Uri? parsedUrl;
      if (rawUrl.isNotEmpty) {
        parsedUrl = Uri.tryParse(rawUrl);
      }
      final host = (parsedUrl?.host.isNotEmpty == true) ? parsedUrl!.host : dns;
      if (host.isEmpty) continue;

      final port = parsedUrl != null && parsedUrl.hasPort ? parsedUrl.port : 7443;
      final useHttps = parsedUrl != null ? parsedUrl.scheme == 'https' : true;
      final name = (entry['name'] ?? '').toString().trim();
      final available = entry['available'] == true;
      final mac = entry['mac']?.toString().trim();
      final id = (entry['id'] ?? 'seed-$host').toString();

      peers.add(
        HostProfile(
          id: 'seed-$id',
          name: name.isNotEmpty ? name : host.split('.').first,
          address: host,
          port: port,
          useHttps: useHttps,
          mode: ConnectionMode.tailscale,
          platform: HostPlatform.fromApi(entry['os']?.toString()),
          source: HostSource.seedPeer,
          macAddress: (mac != null && mac.isNotEmpty) ? mac : null,
          online: available,
          tailRemoteReady: available,
          latencyMs: (entry['latencyMs'] as num?)?.toInt(),
          networkPath: entry['networkPath']?.toString(),
        ),
      );
    }
    return peers;
  }

  /// Parses the JSON object returned by Tailscale Cloud API
  /// `GET /api/v2/tailnet/{tailnet}/devices`.
  static List<HostProfile> parseTailscaleDevicesJson(
    String body, {
    bool desktopOnly = true,
  }) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic> || decoded['devices'] is! List) {
      throw const DiscoveryException(
        'Unexpected Tailscale API response format.',
      );
    }

    final devices = decoded['devices'] as List<dynamic>;
    final hosts = <HostProfile>[];
    for (final item in devices) {
      if (item is! Map<String, dynamic>) continue;
      final osRaw = (item['os'] ?? '').toString();
      final platform = HostPlatform.fromApi(osRaw);
      if (desktopOnly && platform == HostPlatform.unknown) {
        continue;
      }

      var dnsName = (item['name'] ?? '').toString().trim();
      while (dnsName.endsWith('.')) {
        dnsName = dnsName.substring(0, dnsName.length - 1);
      }

      final addresses = (item['addresses'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const <String>[];
      final ipv4 = addresses.firstWhere(
        (ip) => ip.contains('.') && !ip.contains(':'),
        orElse: () => addresses.isNotEmpty ? addresses.first : '',
      );

      final address = dnsName.isNotEmpty ? dnsName : ipv4;
      if (address.isEmpty) continue;

      final hostname = (item['hostname'] ?? '').toString().trim();
      final displayName = hostname.isNotEmpty
          ? hostname
          : (dnsName.isNotEmpty ? dnsName.split('.').first : ipv4);

      bool? online;
      if (item['connectedToControl'] is bool) {
        online = item['connectedToControl'] as bool;
      } else if (item['lastSeen'] != null) {
        final seen = DateTime.tryParse(item['lastSeen'].toString());
        if (seen != null) {
          online = DateTime.now().toUtc().difference(seen.toUtc()).inMinutes < 5;
        }
      }

      final deviceId = (item['nodeId'] ?? item['id'] ?? address).toString();

      hosts.add(
        HostProfile(
          id: 'ts-$deviceId',
          name: displayName,
          address: address,
          port: 7443,
          useHttps: true,
          mode: ConnectionMode.tailscale,
          platform: platform,
          source: HostSource.tailscaleApi,
          tailscaleIp: ipv4.isNotEmpty ? ipv4 : null,
          online: online,
          tailRemoteReady: false,
        ),
      );
    }
    return hosts;
  }

  /// Probes `GET /api/device` on a host to check whether TailRemote is running.
  Future<DeviceProbeResult?> probeDevice(Uri baseUri) async {
    final stopwatch = Stopwatch()..start();
    try {
      final response = await _http
          .get(baseUri.replace(path: '/api/device'))
          .timeout(probeTimeout);
      stopwatch.stop();
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['service']?.toString() != 'tailremote') return null;

      String? mac;
      final lan = decoded['lan'];
      if (lan is List && lan.isNotEmpty && lan.first is Map<String, dynamic>) {
        mac = (lan.first as Map<String, dynamic>)['mac']?.toString();
      }
      return DeviceProbeResult(
        isTailRemote: true,
        name: decoded['name']?.toString(),
        viewing: decoded['viewing'] == true,
        latencyMs: stopwatch.elapsedMilliseconds.clamp(1, 9999),
        macAddress: (mac != null && mac.isNotEmpty) ? mac : null,
      );
    } catch (_) {
      return null;
    }
  }

  /// Queries a TailRemote Seed Host's `GET /api/peers?refresh=1`, plus probes
  /// the seed host itself via `/api/device` so it is included too.
  Future<List<HostProfile>> discoverFromSeedHost(
    String rawSeedUrl, {
    bool probeDevices = true,
  }) async {
    final seedUri = normalizeSeedUri(rawSeedUrl);
    final peersUri = seedUri.replace(
      path: '/api/peers',
      queryParameters: const {'refresh': '1'},
    );

    late http.Response response;
    try {
      response = await _http.get(peersUri).timeout(requestTimeout);
    } on TimeoutException {
      throw DiscoveryException(
        'Timed out reaching seed host ${seedUri.host}:${seedUri.port}. Ensure Tailscale is connected and TailRemote is running.',
      );
    } catch (e) {
      throw DiscoveryException(
        'Could not reach seed host ${seedUri.host}:${seedUri.port}: $e',
      );
    }

    if (response.statusCode == 403) {
      throw const DiscoveryException(
        'Seed host rejected /api/peers (403). Connect over Tailscale (port 7443), not Direct LAN.',
        statusCode: 403,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DiscoveryException(
        'Seed host returned HTTP ${response.statusCode} for /api/peers.',
        statusCode: response.statusCode,
      );
    }

    final peers = parseSeedPeersJson(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );

    // Probe the seed host itself and online peers for live /api/device metadata.
    final results = <HostProfile>[...peers];
    if (probeDevices) {
      final seedProbe = await probeDevice(seedUri);
      if (seedProbe != null && seedProbe.isTailRemote) {
        results.insert(
          0,
          HostProfile(
            id: 'seed-self-${seedUri.host}',
            name: (seedProbe.name?.isNotEmpty == true)
                ? seedProbe.name!
                : seedUri.host.split('.').first,
            address: seedUri.host,
            port: seedUri.port,
            useHttps: seedUri.scheme == 'https',
            mode: ConnectionMode.tailscale,
            source: HostSource.seedPeer,
            macAddress: seedProbe.macAddress,
            online: true,
            tailRemoteReady: true,
            latencyMs: seedProbe.latencyMs,
          ),
        );
      }

      final enriched = await _probePeerList(results);
      return mergeHostLists(const [], enriched);
    }

    return mergeHostLists(const [], results);
  }

  /// Queries Tailscale Cloud REST API `GET /api/v2/tailnet/{tailnet}/devices`
  /// using a read-only API key (never logged) and optionally probes `/api/device`.
  Future<List<HostProfile>> discoverFromTailscaleApi({
    required String apiKey,
    String tailnet = '-',
    bool probeDevices = true,
  }) async {
    final token = apiKey.trim();
    if (token.isEmpty) {
      throw const DiscoveryException('Enter a Tailscale API key first.');
    }
    final cleanTailnet = tailnet.trim().isEmpty ? '-' : tailnet.trim();
    final uri = Uri.https(
      'api.tailscale.com',
      '/api/v2/tailnet/${Uri.encodeComponent(cleanTailnet)}/devices',
    );

    late http.Response response;
    try {
      response = await _http.get(
        uri,
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      ).timeout(requestTimeout);
    } on TimeoutException {
      throw const DiscoveryException(
        'Timed out contacting Tailscale API. Check your internet connection.',
      );
    } catch (_) {
      throw const DiscoveryException(
        'Network error while contacting Tailscale API.',
      );
    }

    if (response.statusCode == 401) {
      throw const DiscoveryException(
        'Tailscale API authentication failed (401). Check that your API key is valid and not expired.',
        statusCode: 401,
      );
    }
    if (response.statusCode == 403) {
      throw const DiscoveryException(
        'Tailscale API access denied (403). Ensure the token has devices:core:read permission and the tailnet name is correct.',
        statusCode: 403,
      );
    }
    if (response.statusCode == 404) {
      throw DiscoveryException(
        'Tailnet "$cleanTailnet" not found (404). Use "-" for your default tailnet.',
        statusCode: 404,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DiscoveryException(
        'Tailscale API returned HTTP ${response.statusCode}.',
        statusCode: response.statusCode,
      );
    }

    final devices = parseTailscaleDevicesJson(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (!probeDevices || devices.isEmpty) {
      return devices;
    }
    return _probePeerList(devices);
  }

  Future<List<HostProfile>> _probePeerList(List<HostProfile> candidates) async {
    return Future.wait(
      candidates.map((host) async {
        if (host.online == false) return host;
      final probe = await probeDevice(host.baseUri);
      if (probe == null || !probe.isTailRemote) return host;
      return host.copyWith(
        name: (probe.name?.isNotEmpty == true && host.source != HostSource.manual)
            ? probe.name
            : host.name,
        online: true,
        tailRemoteReady: true,
        latencyMs: probe.latencyMs ?? host.latencyMs,
        macAddress: probe.macAddress ?? host.macAddress,
      );
      }),
    );
  }

  /// Merges and deduplicates existing saved hosts with newly discovered peers.
  ///
  /// Preserves user-saved manual entries (name, id, lastConnectedAt) while
  /// refreshing live online/TailRemote status, latency, OS, and MAC address.
  static List<HostProfile> mergeHostLists(
    List<HostProfile> existing,
    List<HostProfile> discovered,
  ) {
    final byKey = <String, HostProfile>{};
    final order = <String>[];

    for (final host in existing) {
      if (host.isDemo) continue;
      final key = host.dedupeKey;
      if (!byKey.containsKey(key)) order.add(key);
      byKey[key] = host;
    }

    for (final peer in discovered) {
      if (peer.isDemo) continue;
      final key = peer.dedupeKey;
      final current = byKey[key];
      if (current == null) {
        order.add(key);
        byKey[key] = peer;
      } else {
        final keepManualName = current.source == HostSource.manual;
        byKey[key] = current.copyWith(
          name: keepManualName ? current.name : peer.name,
          platform: peer.platform != HostPlatform.unknown
              ? peer.platform
              : current.platform,
          macAddress: peer.macAddress ?? current.macAddress,
          tailscaleIp: peer.tailscaleIp ?? current.tailscaleIp,
          online: peer.online ?? current.online,
          tailRemoteReady: peer.tailRemoteReady || current.tailRemoteReady,
          latencyMs: peer.latencyMs ?? current.latencyMs,
          networkPath: peer.networkPath ?? current.networkPath,
          pinned: current.pinned || peer.pinned,
          lastConnectedAt: current.lastConnectedAt ?? peer.lastConnectedAt,
        );
      }
    }

    final merged = [for (final key in order) byKey[key]!];
    merged.sort((a, b) {
      // Pinned/saved favorites first, then TailRemote-ready online, then online, then alphabetical.
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final aScore = (a.tailRemoteReady ? 2 : 0) + (a.online == true ? 1 : 0);
      final bScore = (b.tailRemoteReady ? 2 : 0) + (b.online == true ? 1 : 0);
      if (aScore != bScore) return bScore.compareTo(aScore);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return merged;
  }

  void dispose() {
    _http.close();
  }
}
