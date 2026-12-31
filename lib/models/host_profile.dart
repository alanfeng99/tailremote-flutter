enum ConnectionMode {
  tailscale,
  directLan,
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

/// Saved TailRemote host connection profile.
class HostProfile {
  const HostProfile({
    required this.id,
    required this.name,
    required this.address,
    this.port = 7443,
    this.useHttps = true,
    this.mode = ConnectionMode.tailscale,
    this.platform = HostPlatform.macos,
    this.macAddress,
    this.lastConnectedAt,
    this.isDemo = false,
  });

  final String id;
  final String name;
  final String address;
  final int port;
  final bool useHttps;
  final ConnectionMode mode;
  final HostPlatform platform;
  final String? macAddress;
  final DateTime? lastConnectedAt;
  final bool isDemo;

  /// Canonical base URI for TailRemote's TailHTTP API (7443 for Tailscale, 7444 for Direct).
  Uri get baseUri {
    final trimmed = address.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Uri.parse(trimmed);
    }
    final scheme = useHttps ? 'https' : 'http';
    return Uri(scheme: scheme, host: trimmed, port: port);
  }

  String get displayAddress => '${baseUri.host}:${baseUri.hasPort ? baseUri.port : port}';

  HostProfile copyWith({
    String? id,
    String? name,
    String? address,
    int? port,
    bool? useHttps,
    ConnectionMode? mode,
    HostPlatform? platform,
    String? macAddress,
    DateTime? lastConnectedAt,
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
      macAddress: macAddress ?? this.macAddress,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      isDemo: isDemo ?? this.isDemo,
    );
  }
}
