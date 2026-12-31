/// Inspects and upgrades WebRTC offer SDPs to match TailRemote's `capture_fit.h`
/// and `web/codec.js` expectations so mobile clients receive sharp high-resolution
/// streams instead of being capped by default H.264 Level 3.1 (`42e01f`).
class SdpOfferAnalysis {
  const SdpOfferAnalysis({
    required this.sdp,
    required this.hasHevc,
    required this.supportsMain10Hdr,
    this.hevcLevel,
  });

  final String sdp;
  final bool hasHevc;
  final bool supportsMain10Hdr;
  final int? hevcLevel;
}

class SdpOptimizer {
  SdpOptimizer._();

  static final _h264ProfileLevelRe = RegExp(
    r'profile-level-id=((?:42e0|4200|4d00|4d40|640c|6400)[0-9a-f]{2})\b',
    caseSensitive: false,
  );
  static final _hevcRtpmapRe = RegExp(
    r'^a=rtpmap:(\d+)\s+(?:H265|HEVC)/90000\b',
    caseSensitive: false,
    multiLine: true,
  );
  static final _hevcLevelRe = RegExp(
    r'level-id=(\d+)\b',
    caseSensitive: false,
  );
  static final _hevcMain10Re = RegExp(
    r'profile-id=2\b',
    caseSensitive: false,
  );

  /// Upgrades H.264 `profile-level-id` level bytes below `0x34` (Level 5.2,
  /// supporting 4K60 / 1440p120 in `capture_fit.h`) to `34`, and extracts
  /// HEVC / HDR10 capabilities from the offer SDP.
  static SdpOfferAnalysis optimizeOffer(
    String rawSdp, {
    int targetH264LevelHex = 0x34,
  }) {
    final upgradedSdp = rawSdp.replaceAllMapped(_h264ProfileLevelRe, (match) {
      final id = match.group(1)!;
      final prefix = id.substring(0, 4);
      final currentLevel = int.tryParse(id.substring(4, 6), radix: 16) ?? 0x1f;
      if (currentLevel >= targetH264LevelHex) {
        return match.group(0)!;
      }
      final nextHex = targetH264LevelHex.toRadixString(16).padLeft(2, '0');
      return 'profile-level-id=$prefix$nextHex';
    });

    final hasHevc = _hevcRtpmapRe.hasMatch(upgradedSdp);
    final supportsMain10Hdr = hasHevc && _hevcMain10Re.hasMatch(upgradedSdp);

    int? hevcLevel;
    if (hasHevc) {
      final lvlMatch = _hevcLevelRe.firstMatch(upgradedSdp);
      final parsed = lvlMatch != null ? int.tryParse(lvlMatch.group(1)!) : null;
      // Level 5.1 (153) supports 4K60 in TailRemote's capture_fit.h.
      hevcLevel = (parsed != null && parsed >= 150) ? parsed : 153;
    }

    return SdpOfferAnalysis(
      sdp: upgradedSdp,
      hasHevc: hasHevc,
      supportsMain10Hdr: supportsMain10Hdr,
      hevcLevel: hevcLevel,
    );
  }
}
