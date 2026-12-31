import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../models/host_status.dart';
import '../models/session_stats.dart';
import '../models/wire_message.dart';
import 'sdp_optimizer.dart';
import 'wire_codec.dart';

/// Pluggable WebRTC media & DataChannel transport interface.
///
/// Implementations wire TailRemote's SDP offer/answer handshake and dual
/// SCTP DataChannels (`input` reliable + `mouse` unreliable) to either native
/// WebRTC ([FlutterWebRtcTransport]) or the built-in [DemoRtcTransport].
abstract class RtcTransport {
  Stream<HostControlMessage> get hostMessages;
  Stream<SessionStats> get statsStream;
  bool get isConnected;

  /// Optional native video surface widget when streaming live WebRTC media.
  Widget? buildVideoView();

  /// Optional lightweight video texture widget for the cursor magnifier loupe.
  Widget? buildLoupeVideoView();

  Future<String> createOfferSdp({required bool audio, required bool preferHevc});
  Future<void> applyAnswerSdp(String sdp);
  void sendInputBinary(Uint8List frame, {bool unreliable = false});
  void sendControlText(String text);
  Future<void> close();
}

/// Interactive simulated transport for the built-in Demo Host.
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

  @override
  Widget? buildVideoView() => null;

  @override
  Widget? buildLoupeVideoView() => null;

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
    if (!_hostMessages.isClosed) await _hostMessages.close();
    if (!_statsController.isClosed) await _statsController.close();
  }
}

/// Live WebRTC transport backed by `flutter_webrtc` (`RTCPeerConnection`,
/// dual SCTP DataChannels `input` + `mouse`, and `RTCVideoView`).
class FlutterWebRtcTransport implements RtcTransport {
  RTCPeerConnection? _pc;
  RTCDataChannel? _inputChannel;
  RTCDataChannel? _mouseChannel;
  RTCVideoRenderer? _renderer;
  MediaStream? _remoteStream;
  Timer? _statsTimer;
  bool _connected = false;
  bool _rendererReady = false;
  bool _closed = false;
  int _lastRxBytes = 0;
  DateTime? _lastStatsAt;
  int _statsLogTick = 0;

  final _hostMessages = StreamController<HostControlMessage>.broadcast();
  final _statsController = StreamController<SessionStats>.broadcast();

  @override
  Stream<HostControlMessage> get hostMessages => _hostMessages.stream;

  @override
  Stream<SessionStats> get statsStream => _statsController.stream;

  @override
  bool get isConnected => _connected;

  @override
  Widget? buildVideoView() {
    if (!_rendererReady || _renderer == null) return null;
    return RTCVideoView(
      _renderer!,
      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
      filterQuality: FilterQuality.high,
    );
  }

  @override
  Widget? buildLoupeVideoView() {
    final renderer = _renderer;
    if (!_rendererReady || renderer == null) return null;
    final texId = renderer.textureId;
    if (texId == null || !renderer.renderVideo) return null;
    return Texture(
      textureId: texId,
      filterQuality: FilterQuality.high,
    );
  }

  @override
  Future<String> createOfferSdp({
    required bool audio,
    required bool preferHevc,
  }) async {
    await _disposePeer();

    final renderer = RTCVideoRenderer();
    await renderer.initialize();
    _renderer = renderer;
    _rendererReady = true;

    // TailRemote negotiates direct peer-to-peer UDP over Tailscale / LAN.
    final pc = await createPeerConnection(<String, dynamic>{
      'iceServers': <dynamic>[],
      'sdpSemantics': 'unified-plan',
    });
    _pc = pc;

    final inputInit = RTCDataChannelInit()..ordered = true;
    final inputChannel = await pc.createDataChannel('input', inputInit);
    _inputChannel = inputChannel;

    inputChannel.onDataChannelState = (state) {
      debugPrint('[TailRemote] [webrtc] inputChannel state=$state');
      if (state == RTCDataChannelState.RTCDataChannelOpen) {
        sendControlText('video-ready');
        sendControlText('request-keyframe');
      }
    };
    inputChannel.onMessage = (message) {
      if (_closed) return;
      if (message.isBinary) {
        final decoded = WireCodec.decodeHostMessage(message.binary);
        if (decoded != null && !_hostMessages.isClosed) {
          _hostMessages.add(decoded);
        }
      }
    };

    final mouseInit = RTCDataChannelInit()
      ..ordered = false
      ..maxRetransmits = 0;
    _mouseChannel = await pc.createDataChannel('mouse', mouseInit);

    pc.onTrack = (RTCTrackEvent event) async {
      if (_closed) return;
      debugPrint(
        '[TailRemote] [webrtc] onTrack kind=${event.track.kind} streams=${event.streams.length}',
      );
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
        _renderer?.srcObject = _remoteStream;
      } else {
        _remoteStream ??= await createLocalMediaStream('tailremote-stream');
        _remoteStream!.addTrack(event.track);
        _renderer?.srcObject = _remoteStream;
      }
    };

    pc.onIceConnectionState = (RTCIceConnectionState state) {
      debugPrint('[TailRemote] [webrtc] iceConnectionState=$state');
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      debugPrint('[TailRemote] [webrtc] connectionState=$state');
      _connected = state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      if (_connected) {
        _startStatsPolling();
      }
    };

    await pc.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );
    if (audio) {
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
    }

    final offer = await pc.createOffer();
    final rawSdp = offer.sdp;
    if (rawSdp == null || rawSdp.isEmpty) {
      throw StateError('WebRTC createOffer returned empty SDP.');
    }

    // Upgrade H.264 profile-level-id to Level 5.2 (0x34) so TailRemote's
    // capture_fit.h does not downscale to ~480p under default Level 3.1.
    final optimized = SdpOptimizer.optimizeOffer(rawSdp);
    try {
      await pc.setLocalDescription(
        RTCSessionDescription(optimized.sdp, offer.type),
      );
      debugPrint('[TailRemote] [webrtc] setLocalDescription(H.264 L5.2 upgraded) OK');
    } catch (e) {
      debugPrint('[TailRemote] [webrtc] setLocalDescription upgraded failed ($e), using raw offer');
      await pc.setLocalDescription(offer);
    }
    final localDesc = await pc.getLocalDescription();
    final finalSdp = localDesc?.sdp ?? offer.sdp;
    if (finalSdp == null || finalSdp.isEmpty) {
      throw StateError('WebRTC localDescription SDP is empty.');
    }
    return finalSdp;
  }

  @override
  Future<void> applyAnswerSdp(String sdp) async {
    final pc = _pc;
    if (pc == null) {
      throw StateError('PeerConnection not initialized.');
    }
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
    _connected = true;
    _startStatsPolling();
  }

  void _startStatsPolling() {
    _statsTimer?.cancel();
    _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final pc = _pc;
      if (_closed || pc == null || _statsController.isClosed) return;
      try {
        final reports = await pc.getStats();
        double fps = 0;
        double rttMs = 0;
        int rxBytes = 0;
        int packetsLost = 0;
        int framesDecoded = 0;
        int width = 0;
        int height = 0;
        String codec = 'WebRTC';

        for (final r in reports) {
          final v = r.values;
          if (r.type == 'inbound-rtp' &&
              (v['kind'] == 'video' || v['mediaType'] == 'video')) {
            fps = _toDouble(v['framesPerSecond']);
            rxBytes = _toInt(v['bytesReceived']);
            packetsLost = _toInt(v['packetsLost']);
            framesDecoded = _toInt(v['framesDecoded']);
            width = _toInt(v['frameWidth']);
            height = _toInt(v['frameHeight']);
          } else if (r.type == 'candidate-pair' &&
              (v['nominated'] == true || v['state'] == 'succeeded')) {
            final rttSec = _toDouble(v['currentRoundTripTime']);
            if (rttSec > 0) rttMs = rttSec * 1000.0;
          } else if (r.type == 'codec') {
            final mime = (v['mimeType'] ?? '').toString().toUpperCase();
            if (mime.contains('H265') || mime.contains('HEVC')) {
              codec = 'HEVC';
            } else if (mime.contains('H264')) {
              codec = 'H.264';
            }
          }
        }

        final now = DateTime.now();
        double bitrateMbps = 0;
        if (_lastStatsAt != null && rxBytes > _lastRxBytes) {
          final dt = now.difference(_lastStatsAt!).inMilliseconds / 1000.0;
          if (dt > 0) {
            bitrateMbps = ((rxBytes - _lastRxBytes) * 8) / (dt * 1000000.0);
          }
        }
        _lastRxBytes = rxBytes;
        _lastStatsAt = now;

        if (!_statsController.isClosed) {
          _statsLogTick++;
          if (_statsLogTick == 1 || _statsLogTick % 5 == 0) {
            debugPrint(
              '[TailRemote] [stats] ${width}x$height @ ${fps.round()}fps · ${bitrateMbps.toStringAsFixed(1)} Mbps · ${rttMs.round()}ms ($codec, lost=$packetsLost)',
            );
          }
          _statsController.add(SessionStats(
            fps: fps,
            rttMs: rttMs,
            bitrateMbps: bitrateMbps,
            codec: codec,
            width: width,
            height: height,
            networkPath: 'direct',
            packetsLost: packetsLost,
            framesDecoded: framesDecoded,
            encoderSummary: 'TailRTC $codec',
            decoderSummary: width > 0
                ? 'Hardware Decoder · $width×$height'
                : 'Hardware Decoder',
          ));
        }
      } catch (_) {
        // Ignore transient getStats errors during teardown.
      }
    });
  }

  static double _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static int _toInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  @override
  void sendInputBinary(Uint8List frame, {bool unreliable = false}) {
    final target = (unreliable &&
            _mouseChannel?.state == RTCDataChannelState.RTCDataChannelOpen)
        ? _mouseChannel
        : _inputChannel;
    if (target?.state != RTCDataChannelState.RTCDataChannelOpen) return;
    target!.send(RTCDataChannelMessage.fromBinary(frame));
  }

  @override
  void sendControlText(String text) {
    if (_inputChannel?.state != RTCDataChannelState.RTCDataChannelOpen) return;
    _inputChannel!.send(RTCDataChannelMessage(text));
  }

  Future<void> _disposePeer() async {
    _statsTimer?.cancel();
    _statsTimer = null;
    _connected = false;
    _rendererReady = false;
    try {
      await _inputChannel?.close();
    } catch (_) {}
    try {
      await _mouseChannel?.close();
    } catch (_) {}
    try {
      await _pc?.close();
    } catch (_) {}
    try {
      _renderer?.srcObject = null;
      await _renderer?.dispose();
    } catch (_) {}
    _inputChannel = null;
    _mouseChannel = null;
    _pc = null;
    _renderer = null;
    _remoteStream = null;
  }

  @override
  Future<void> close() async {
    _closed = true;
    await _disposePeer();
    if (!_hostMessages.isClosed) await _hostMessages.close();
    if (!_statsController.isClosed) await _statsController.close();
  }
}
