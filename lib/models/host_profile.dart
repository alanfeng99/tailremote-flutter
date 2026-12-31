enum ConnectionMode {
  tailscale,
  directLan,
}

enum HostSource {
  manual,
  seedPeer,
  tailscaleApi,
  demo;

  static HostSource fromJson(String? value) {
    return switch (value) {
      'seedPeer' => HostSource.seedPeer,
      'tailscaleApi' => HostSource.tailscaleApi,
      'demo' => HostSource.demo,
      _ => HostSource.manual,
    };
  }
}

enum HostPlatform {
  macos,
  windows,
  linux,
  unknown;

  static HostPlatform fromApi(String? value) {
    return switch (value?.toLowerCase()) {
      'macos' || 'darwin' => HostPlatform.macos,
      'windows' || 'win32' => HostPlatform.windows,
      'linux' => HostPlatform.linux,
      _ => HostPlatform.unknown,
    };
  }

  String get label => switch (this) {
        HostPlatform.macos => 'macOS',
        HostPlatform.windows => 'Windows',
        HostPlatform.linux => 'Linux',
        HostPlatform.unknown => 'Host',
      };
}

/// Saved or discovered TailRemote host connection profile.
class HostProfile {
  const HostProfile({
    required this.id,
    required this.name,
    required this.address,
    this.port = 7443,
    this.useHttps = true,
    this.mode = ConnectionMode.tailscale,
    this.platform = HostPlatform.unknown,
    this.source = HostSource.manual,
    this.macAddress,
    this.tailscaleIp,
    this.online,
    this.tailRemoteReady = false,
    this.latencyMs,
    this.networkPath,
    this.lastConnectedAt,
    this.pinned = false,
    this.isDemo = false,
  });

  final String id;
  final String name;
  final String address;
  final int port;
  final bool useHttps;
  final ConnectionMode mode;
  final HostPlatform platform;
  final HostSource source;
  final String? macAddress;
  final String? tailscaleIp;
  final bool? online;
  final bool tailRemoteReady;
  final int? latencyMs;
  final String? networkPath;
  final DateTime? lastConnectedAt;
  final bool pinned;
  final bool isDemo;

  /// Canonical host string without trailing MagicDNS dot.
  String get normalizedHost {
    var trimmed = address.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final parsed = Uri.tryParse(trimmed);
      if (parsed != null && parsed.host.isNotEmpty) {
        trimmed = parsed.host;
      }
    }
    while (trimmed.endsWith('.')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed.toLowerCase();
  }

  /// Deduplication key across manual, seed-host, and Tailscale Cloud API entries.
  String get dedupeKey => '$normalizedHost:$port';

  /// Canonical base URI for TailRemote's TailHTTP API (7443 for Tailscale, 7444 for Direct).
  /// Always strips trailing slashes, paths, queries, and trailing MagicDNS dots.
  Uri get baseUri {
    final trimmed = address.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final parsed = Uri.parse(trimmed);
      var cleanHost = parsed.host;
      while (cleanHost.endsWith('.')) {
        cleanHost = cleanHost.substring(0, cleanHost.length - 1);
      }
      return Uri(
        scheme: parsed.scheme,
        host: cleanHost,
        port: parsed.hasPort ? parsed.port : port,
      );
    }
    final cleanHost = normalizedHost;
    final scheme = useHttps ? 'https' : 'http';
    return Uri(scheme: scheme, host: cleanHost, port: port);
  }

  String get displayAddress =>
      '${baseUri.host}:${baseUri.hasPort ? baseUri.port : port}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'port': port,
        'useHttps': useHttps,
        'mode': mode.name,
        'platform': platform.name,
        'source': source.name,
        'macAddress': macAddress,
        'tailscaleIp': tailscaleIp,
        'online': online,
        'tailRemoteReady': tailRemoteReady,
        'latencyMs': latencyMs,
        'networkPath': networkPath,
        'lastConnectedAt': lastConnectedAt?.toIso8601String(),
        'pinned': pinned,
        'isDemo': isDemo,
      };

  factory HostProfile.fromJson(Map<String, dynamic> json) {
    final modeName = json['mode']?.toString();
    return HostProfile(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Host').toString(),
      address: (json['address'] ?? '').toString(),
      port: (json['port'] as num?)?.toInt() ?? 7443,
      useHttps: json['useHttps'] != false,
      mode: modeName == ConnectionMode.directLan.name
          ? ConnectionMode.directLan
          : ConnectionMode.tailscale,
      platform: HostPlatform.fromApi(json['platform']?.toString()),
      source: HostSource.fromJson(json['source']?.toString()),
      macAddress: json['macAddress']?.toString(),
      tailscaleIp: json['tailscaleIp']?.toString(),
      online: json['online'] is bool ? json['online'] as bool : null,
      tailRemoteReady: json['tailRemoteReady'] == true,
      latencyMs: (json['latencyMs'] as num?)?.toInt(),
      networkPath: json['networkPath']?.toString(),
      lastConnectedAt: json['lastConnectedAt'] != null
          ? DateTime.tryParse(json['lastConnectedAt'].toString())
          : null,
      pinned: json['pinned'] == true,
      isDemo: json['isDemo'] == true,
    );
  }

  HostProfile copyWith({
    String? id,
    String? name,
    String? address,
    int? port,
    bool? useHttps,
    ConnectionMode? mode,
    HostPlatform? platform,
    HostSource? source,
    String? macAddress,
    String? tailscaleIp,
    bool? online,
    bool? tailRemoteReady,
    int? latencyMs,
    String? networkPath,
    DateTime? lastConnectedAt,
    bool? pinned,
    bool? isDemo,
  }) {
    return HostProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      port: port ?? this.port,
      useHttps: useHttps ?? this.useHttps,
      mode: mode ?? this.mode,
      platform: platform ?? this.platform,
      source: source ?? this.source,
      macAddress: macAddress ?? this.macAddress,
      tailscaleIp: tailscaleIp ?? this.tailscaleIp,
      online: online ?? this.online,
      tailRemoteReady: tailRemoteReady ?? this.tailRemoteReady,
      latencyMs: latencyMs ?? this.latencyMs,
      networkPath: networkPath ?? this.networkPath,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      pinned: pinned ?? this.pinned,
      isDemo: isDemo ?? this.isDemo,
    );
  }
}
