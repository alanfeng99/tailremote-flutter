/// Live WebRTC & TailVision stream diagnostics mirrored from `web/rtc-stats.js`
/// and `GET /api/sessions/:id/stats`.
class SessionStats {
  const SessionStats({
    this.fps = 0,
    this.rttMs = 0,
    this.bitrateMbps = 0,
    this.codec = 'HEVC',
    this.width = 0,
    this.height = 0,
    this.networkPath = 'direct',
    this.packetsLost = 0,
    this.framesDecoded = 0,
    this.hdrActive = false,
    this.encoderSummary = 'Hardware HEVC',
    this.decoderSummary = 'Hardware Decoder',
  });

  final double fps;
  final double rttMs;
  final double bitrateMbps;
  final String codec;
  final int width;
  final int height;
  final String networkPath;
  final int packetsLost;
  final int framesDecoded;
  final bool hdrActive;
  final String encoderSummary;
  final String decoderSummary;

  /// Formats TailRemote's `networkPath` (`direct`, `peer-relay`, `relay:<region>`).
  static String formatNetworkPath(String path) {
    if (path.isEmpty) return 'Connecting';
    if (path == 'direct') return 'Direct P2P';
    if (path == 'peer-relay') return 'Peer Relay';
    if (path.startsWith('relay:')) {
      final region = path.substring(6).trim();
      return region.isNotEmpty ? 'DERP ($region)' : 'DERP Relay';
    }
    return path;
  }

  bool get isRelayed => networkPath.startsWith('relay:');

  String get formattedPath => formatNetworkPath(networkPath);

  String get hudLine {
    final parts = <String>[
      if (width > 0 && height > 0)
        '$width×$height${fps > 0 ? " @ ${fps.round()} fps" : ""}'
      else if (fps > 0)
        '${fps.round()} fps',
      if (bitrateMbps > 0) '${bitrateMbps.toStringAsFixed(1)} Mbps',
      if (rttMs > 0) '${rttMs.round()} ms',
      if (codec.isNotEmpty) codec,
      if (hdrActive) 'HDR10',
      formattedPath,
    ];
    return parts.isEmpty ? 'Connecting…' : parts.join(' · ');
  }

  SessionStats copyWith({
    double? fps,
    double? rttMs,
    double? bitrateMbps,
    String? codec,
    int? width,
    int? height,
    String? networkPath,
    int? packetsLost,
    int? framesDecoded,
    bool? hdrActive,
    String? encoderSummary,
    String? decoderSummary,
  }) {
    return SessionStats(
      fps: fps ?? this.fps,
      rttMs: rttMs ?? this.rttMs,
      bitrateMbps: bitrateMbps ?? this.bitrateMbps,
      codec: codec ?? this.codec,
      width: width ?? this.width,
      height: height ?? this.height,
      networkPath: networkPath ?? this.networkPath,
      packetsLost: packetsLost ?? this.packetsLost,
      framesDecoded: framesDecoded ?? this.framesDecoded,
      hdrActive: hdrActive ?? this.hdrActive,
      encoderSummary: encoderSummary ?? this.encoderSummary,
      decoderSummary: decoderSummary ?? this.decoderSummary,
    );
  }
}
