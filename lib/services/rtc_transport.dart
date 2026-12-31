import 'dart:async';
import 'dart:typed_data';

import '../models/host_profile.dart';
import '../models/host_status.dart';
import '../models/session_stats.dart';
import '../models/wire_message.dart';

/// Pluggable WebRTC media & DataChannel transport interface.
///
/// Implementations wire TailRemote's SDP offer/answer handshake and dual
/// SCTP DataChannels (`input` reliable + `mouse` unreliable) to either a
/// native WebRTC stack (`flutter_webrtc`) or the built-in [DemoRtcTransport].
abstract class RtcTransport {
  Stream<HostControlMessage> get hostMessages;
  Stream<SessionStats> get statsStream;
  bool get isConnected;

  Future<String> createOfferSdp({required bool audio, required bool preferHevc});
  Future<void> applyAnswerSdp(String sdp);
  void sendInputBinary(Uint8List frame, {bool unreliable = false});
  void sendControlText(String text);
  Future<void> close();
}

/// Interactive simulated transport for the built-in Demo Host.
///
/// Allows immediate exploration and testing of the entire TailRemote viewer
/// experience (multi-display switching, virtual display creation, Maxxing vs
/// Data Saver, Stats HUD, binary input packets, clipboard sync, and file queue)
/// without requiring a live host on the network.
class DemoRtcTransport implements RtcTransport {
  DemoRtcTransport({
    required this.profile,
    this.initialDataSaver = false,
  });

  final HostProfile profile;
  bool initialDataSaver;
  bool _connected = false;
  Timer? _statsTimer;
  int _framesDecoded = 0;
  int _inputPacketsSent = 0;

  final _hostMessages = StreamController<HostControlMessage>.broadcast();
  final _statsController = StreamController<SessionStats>.broadcast();

  int get inputPacketsSent => _inputPacketsSent;

  @override
  Stream<HostControlMessage> get hostMessages => _hostMessages.stream;

  @override
  Stream<SessionStats> get statsStream => _statsController.stream;

  @override
  bool get isConnected => _connected;

  void updateQualityMode({required bool dataSaver, required DisplayInfo display}) {
    initialDataSaver = dataSaver;
    if (_connected) {
      _emitStats(display);
    }
  }

  @override
  Future<String> createOfferSdp({
    required bool audio,
    required bool preferHevc,
  }) async {
    return 'v=0\r\no=tailremote-flutter 0 0 IN IP4 127.0.0.1\r\ns=TailRemote\r\n';
  }

  @override
  Future<void> applyAnswerSdp(String sdp) async {
    _connected = true;
    _hostMessages.add(const CursorEmbeddedMessage(embedded: false));
    _hostMessages.add(const CursorShapeMessage(cursor: 'default'));
    _emitStats(const DisplayInfo(
      id: 'demo-main',
      name: 'Studio Display',
      width: 2560,
      height: 1440,
      pixelWidth: 5120,
      pixelHeight: 2880,
      refreshRate: 120,
      primary: true,
      hdr: true,
    ));
    _statsTimer?.cancel();
    _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_connected) return;
      _emitStats(const DisplayInfo(
        id: 'demo-main',
        name: 'Studio Display',
        width: 2560,
        height: 1440,
        pixelWidth: 5120,
        pixelHeight: 2880,
        refreshRate: 120,
        primary: true,
        hdr: true,
      ));
    });
  }

  void _emitStats(DisplayInfo display) {
    final targetFps = initialDataSaver ? 30.0 : display.refreshRate;
    _framesDecoded += targetFps.round();
    final jitter = (_framesDecoded % 5) * 0.4;
    _statsController.add(SessionStats(
      fps: targetFps - (initialDataSaver ? 0.2 : 0.4),
      rttMs: (profile.mode == ConnectionMode.directLan ? 3.2 : 11.4) + jitter,
      bitrateMbps: initialDataSaver ? 2.4 : 18.6 + (jitter * 0.6),
      codec: initialDataSaver ? 'H.264' : 'HEVC',
      width: display.pixelWidth,
      height: display.pixelHeight,
      networkPath: 'direct',
      packetsLost: 0,
      framesDecoded: _framesDecoded,
      hdrActive: display.hdr && !initialDataSaver,
      encoderSummary: initialDataSaver
          ? 'VideoToolbox H.264 · 30 fps · Data Saver'
          : 'VideoToolbox HEVC Main10 · ${targetFps.round()} fps · TailVision',
      decoderSummary: 'Hardware Decoder · 0 dropped',
    ));
  }

  @override
  void sendInputBinary(Uint8List frame, {bool unreliable = false}) {
    _inputPacketsSent++;
  }

  @override
  void sendControlText(String text) {
    if (text == 'sas') {
      _hostMessages.add(const SasResultMessage(ok: true));
    }
  }

  @override
  Future<void> close() async {
    _connected = false;
    _statsTimer?.cancel();
    _statsTimer = null;
    await _hostMessages.close();
    await _statsController.close();
  }
}

/// Adapter stub for wiring native WebRTC (`flutter_webrtc`) to live TailRemote hosts.
///
/// See `README.md` for exact `flutter_webrtc` integration steps on iOS, Android,
/// macOS, Windows, Linux, and Web.
class WebRtcTransportAdapter implements RtcTransport {
  final _hostMessages = StreamController<HostControlMessage>.broadcast();
  final _statsController = StreamController<SessionStats>.broadcast();
  bool _connected = false;

  @override
  Stream<HostControlMessage> get hostMessages => _hostMessages.stream;

  @override
  Stream<SessionStats> get statsStream => _statsController.stream;

  @override
  bool get isConnected => _connected;

  @override
  Future<String> createOfferSdp({
    required bool audio,
    required bool preferHevc,
  }) async {
    // RFC 4566 / WebRTC-compliant offer shell with ICE/DTLS/SCTP attributes for
    // TailRTC signaling verification; replace with RTCPeerConnection.createOffer()
    // when flutter_webrtc is enabled for live media decoding.
    const ufrag = 'trfl';
    const pwd = 'tailremoteflutterstubpwd01234567';
    const fp =
        '00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF';
    final bundleMids = audio ? '0 1 2' : '0 1';
    final dataMid = audio ? '2' : '1';
    return [
      'v=0',
      'o=- 42424242 2 IN IP4 127.0.0.1',
      's=-',
      't=0 0',
      'a=group:BUNDLE $bundleMids',
      'a=msid-semantic: WMS',
      'm=video 9 UDP/TLS/RTP/SAVPF 96',
      'c=IN IP4 0.0.0.0',
      'a=rtcp:9 IN IP4 0.0.0.0',
      'a=ice-ufrag:$ufrag',
      'a=ice-pwd:$pwd',
      'a=fingerprint:sha-256 $fp',
      'a=setup:actpass',
      'a=mid:0',
      'a=recvonly',
      'a=rtcp-mux',
      if (preferHevc) 'a=rtpmap:96 H265/90000' else 'a=rtpmap:96 H264/90000',
      if (audio) ...[
        'm=audio 9 UDP/TLS/RTP/SAVPF 111',
        'c=IN IP4 0.0.0.0',
        'a=rtcp:9 IN IP4 0.0.0.0',
        'a=ice-ufrag:$ufrag',
        'a=ice-pwd:$pwd',
        'a=fingerprint:sha-256 $fp',
        'a=setup:actpass',
        'a=mid:1',
        'a=recvonly',
        'a=rtcp-mux',
        'a=rtpmap:111 opus/48000/2',
      ],
      'm=application 9 UDP/DTLS/SCTP webrtc-datachannel',
      'c=IN IP4 0.0.0.0',
      'a=ice-ufrag:$ufrag',
      'a=ice-pwd:$pwd',
      'a=fingerprint:sha-256 $fp',
      'a=setup:actpass',
      'a=mid:$dataMid',
      'a=sctp-port:5000',
      '',
    ].join('\r\n');
  }

  @override
  Future<void> applyAnswerSdp(String sdp) async {
    _connected = true;
    _statsController.add(const SessionStats(
      fps: 60,
      rttMs: 14,
      bitrateMbps: 12.0,
      codec: 'HEVC',
      networkPath: 'direct',
      encoderSummary: 'TailRTC Signaling Active',
      decoderSummary: 'Attach flutter_webrtc for live video decode',
    ));
  }

  @override
  void sendInputBinary(Uint8List frame, {bool unreliable = false}) {
    // Forward to RTCDataChannel('input') / RTCDataChannel('mouse').
  }

  @override
  void sendControlText(String text) {
    // Forward control string ('video-ready', 'request-keyframe', 'sas') to 'input' channel.
  }

  @override
  Future<void> close() async {
    _connected = false;
    await _hostMessages.close();
    await _statsController.close();
  }
}
