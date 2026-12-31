/// Local discovery configuration for Seed Host (`GET /api/peers`) and
/// Tailscale Cloud REST API (`GET /api/v2/tailnet/{tailnet}/devices`).
class DiscoverySettings {
  const DiscoverySettings({
    this.seedHostUrl = '',
    this.tailnet = '-',
    this.tailscaleApiKey = '',
    this.lastDiscoveryAt,
  });

  final String seedHostUrl;
  final String tailnet;
  final String tailscaleApiKey;
  final DateTime? lastDiscoveryAt;

  bool get hasSeedHost => seedHostUrl.trim().isNotEmpty;
  bool get hasTailscaleApi => tailscaleApiKey.trim().isNotEmpty;
  bool get hasAnyDiscoveryMethod => hasSeedHost || hasTailscaleApi;

  String get effectiveTailnet {
    final trimmed = tailnet.trim();
    return trimmed.isEmpty ? '-' : trimmed;
  }

  Map<String, dynamic> toJson() => {
        'seedHostUrl': seedHostUrl,
        'tailnet': tailnet,
        'tailscaleApiKey': tailscaleApiKey,
        'lastDiscoveryAt': lastDiscoveryAt?.toIso8601String(),
      };

  factory DiscoverySettings.fromJson(Map<String, dynamic> json) {
    return DiscoverySettings(
      seedHostUrl: (json['seedHostUrl'] ?? '').toString(),
      tailnet: (json['tailnet'] ?? '-').toString(),
      tailscaleApiKey: (json['tailscaleApiKey'] ?? '').toString(),
      lastDiscoveryAt: json['lastDiscoveryAt'] != null
          ? DateTime.tryParse(json['lastDiscoveryAt'].toString())
          : null,
    );
  }

  DiscoverySettings copyWith({
    String? seedHostUrl,
    String? tailnet,
    String? tailscaleApiKey,
    DateTime? lastDiscoveryAt,
  }) {
    return DiscoverySettings(
      seedHostUrl: seedHostUrl ?? this.seedHostUrl,
      tailnet: tailnet ?? this.tailnet,
      tailscaleApiKey: tailscaleApiKey ?? this.tailscaleApiKey,
      lastDiscoveryAt: lastDiscoveryAt ?? this.lastDiscoveryAt,
    );
  }

  @override
  String toString() =>
      'DiscoverySettings(seedHostUrl: $seedHostUrl, tailnet: $effectiveTailnet, hasApiKey: $hasTailscaleApi)';
}
