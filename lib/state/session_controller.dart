import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';
import '../models/host_status.dart';
import '../models/session_stats.dart';
import '../models/stream_prefs.dart';
import '../models/transfer_item.dart';
import '../models/wire_message.dart';
import '../services/rtc_transport.dart';
import '../services/sdp_optimizer.dart';
import '../services/tailremote_api.dart';
import '../services/wire_codec.dart';

enum ConnectionPhase {
  idle,
  connecting,
  authRequired,
  sessionLocked,
  connected,
  error,
}

/// Manages a TailRemote viewer session lifecycle, signaling, input dispatch,
/// display management, clipboard sync, and file transfer queue.
class SessionController extends ChangeNotifier {
  SessionController({
    required this.profile,
    TailRemoteApiClient? apiClient,
    RtcTransport? transport,
    this.onStatusLoaded,
  })  : _api = apiClient ?? TailRemoteApiClient(baseUri: profile.baseUri),
        _transport = transport ??
            (profile.isDemo
                ? DemoRtcTransport(profile: profile)
                : FlutterWebRtcTransport());

  final HostProfile profile;
  final TailRemoteApiClient _api;
  final RtcTransport _transport;
  final ValueChanged<HostStatus>? onStatusLoaded;

  ConnectionPhase _phase = ConnectionPhase.idle;
  HostStatus? _hostStatus;
  DisplayInfo? _activeDisplay;
  StreamPrefs _prefs = const StreamPrefs();
  SessionStats _stats = const SessionStats();
  String? _sessionId;
  String? _errorMessage;
  String? _statusMessage;
  String? _toastMessage;
  String _remoteClipboard = '';
  bool _pairingPending = false;
  bool _authSubmitting = false;
  bool _unlockSubmitting = false;
  bool _cursorEmbedded = false;
  String _cursorShape = 'default';
  Offset _cursorPosition = const Offset(0.5, 0.5);
  int _pointerSeq = 0;
  int _packetsSent = 0;
  int _clickSequence = 0;
  int _pingSequence = 0;
  final List<TransferItem> _transfers = [];
  final List<String> _recentInputLog = [];

  StreamSubscription<HostControlMessage>? _hostMsgSub;
  StreamSubscription<SessionStats>? _statsSub;
  Timer? _pairPollTimer;
  Timer? _toastTimer;
  bool _disposed = false;

  ConnectionPhase get phase => _phase;
  HostStatus? get hostStatus => _hostStatus;
  DisplayInfo? get activeDisplay => _activeDisplay;
  StreamPrefs get prefs => _prefs;
  SessionStats get stats => _stats;
  String? get sessionId => _sessionId;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;
  String? get toastMessage => _toastMessage;
  String get remoteClipboard => _remoteClipboard;
  bool get pairingPending => _pairingPending;
  bool get authSubmitting => _authSubmitting;
  bool get unlockSubmitting => _unlockSubmitting;
  bool get cursorEmbedded => _cursorEmbedded;
  String get cursorShape => _cursorShape;
  Offset get cursorPosition => _cursorPosition;
  int get packetsSent => _packetsSent;
  int get clickSequence => _clickSequence;
  int get pingSequence => _pingSequence;
  List<TransferItem> get transfers => List.unmodifiable(_transfers);
  List<String> get recentInputLog => List.unmodifiable(_recentInputLog);
  Widget? get videoView => _transport.buildVideoView();
  Widget? get loupeVideoView => _transport.buildLoupeVideoView();

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  void showToast(String message, {Duration duration = const Duration(seconds: 3)}) {
    _toastMessage = message;
    _toastTimer?.cancel();
    _toastTimer = Timer(duration, () {
      _toastMessage = null;
      _safeNotify();
    });
    _safeNotify();
  }

  void dismissToast() {
    _toastTimer?.cancel();
    _toastMessage = null;
    _safeNotify();
  }

  /// Starts the session: fetches `/api/status`, checks auth/lock state, and negotiates WebRTC.
  Future<void> connect() async {
    _pairPollTimer?.cancel();
    _errorMessage = null;
    _phase = ConnectionPhase.connecting;
    _statusMessage = 'Connecting to ${profile.name}…';
    _safeNotify();

    _bindTransportStreams();

    if (profile.isDemo) {
      await _connectDemo();
      return;
    }

    var step = 'status';
    try {
      debugPrint('[TailRemote] [status] GET ${profile.baseUri}/api/status');
      final status = await _api.getStatus();
      debugPrint(
        '[TailRemote] [status] OK host=${status.name} platform=${status.platform.name} displays=${status.displays.length} codecs=${status.codecs} sameDevice=${status.sameDevice}',
      );
      _hostStatus = status;
      onStatusLoaded?.call(status);

      if (status.sessionLocked) {
        _phase = ConnectionPhase.sessionLocked;
        _statusMessage = '${status.name} is locked';
        _safeNotify();
        return;
      }

      if (status.sameDevice) {
        _phase = ConnectionPhase.error;
        _errorMessage = 'Cannot connect to the same device.';
        _safeNotify();
        return;
      }

      if (!status.screenRecording && status.platform == HostPlatform.macos) {
        _phase = ConnectionPhase.error;
        _errorMessage = 'Grant Screen Recording permission on macOS host.';
        _safeNotify();
        return;
      }

      if (status.displays.isEmpty) {
        _phase = ConnectionPhase.error;
        _errorMessage = 'No active displays found. Create a virtual display on the host.';
        _safeNotify();
        return;
      }

      _activeDisplay ??= status.displays.firstWhere(
        (d) => d.primary,
        orElse: () => status.displays.first,
      );

      step = 'webrtc-offer';
      await _negotiateWebRtc();
    } on TailRemoteApiException catch (e) {
      debugPrint(
        '[TailRemote] [$step] TailRemoteApiException status=${e.statusCode} code=${e.code} auth=${e.authRequired} msg=${e.message}',
      );
      if (e.authRequired || e.statusCode == 401) {
        _phase = ConnectionPhase.authRequired;
        _statusMessage = 'Enter the 6-character code or approve on ${profile.name}';
        _safeNotify();
        unawaited(_startHostApprovalPolling());
        return;
      }
      if (e.code == 'session-locked') {
        _phase = ConnectionPhase.sessionLocked;
        _statusMessage = '${profile.name} is locked';
        _safeNotify();
        return;
      }
      _phase = ConnectionPhase.error;
      _errorMessage = '[$step] HTTP ${e.statusCode ?? "?"}: ${e.message}';
      _safeNotify();
    } catch (e, st) {
      debugPrint('[TailRemote] [$step] Exception: $e\n$st');
      _phase = ConnectionPhase.error;
      _errorMessage = '[$step] Unable to reach ${profile.displayAddress}: $e';
      _safeNotify();
    }
  }

  Future<void> _connectDemo() async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (_disposed) return;

    _hostStatus = const HostStatus(
      name: 'Studio Mac (Demo)',
      platform: HostPlatform.macos,
      codecs: ['H265', 'H264'],
      supportsQualityMode: true,
      virtualDisplays: true,
      canUnlock: true,
      displays: [
        DisplayInfo(
          id: 'demo-main',
          name: 'Studio Display',
          width: 2560,
          height: 1440,
          pixelWidth: 5120,
          pixelHeight: 2880,
          refreshRate: 120,
          primary: true,
          hdr: true,
        ),
        DisplayInfo(
          id: 'demo-virtual-1',
          name: 'TailRemote Virtual',
          width: 1920,
          height: 1080,
          pixelWidth: 3840,
          pixelHeight: 2160,
          refreshRate: 60,
          isVirtual: true,
        ),
      ],
      update: HostUpdateInfo(
        state: 'idle',
        current: '1.8.0',
      ),
    );
    _activeDisplay = _hostStatus!.displays.first;
    _remoteClipboard = 'tailremote status --json';
    _sessionId = 'demo-session-01';

    final offer = await _transport.createOfferSdp(
      audio: _prefs.audio,
      preferHevc: _prefs.codec != VideoCodecPreference.h264,
    );
    await _transport.applyAnswerSdp(offer);
    _phase = ConnectionPhase.connected;
    _statusMessage = null;
    _safeNotify();
  }

  void _bindTransportStreams() {
    _hostMsgSub?.cancel();
    _statsSub?.cancel();

    _hostMsgSub = _transport.hostMessages.listen(_handleHostControlMessage);
    _statsSub = _transport.statsStream.listen((nextStats) {
      _stats = nextStats;
      _safeNotify();
    });
  }

  static int _quantizeFrameRate(int desiredFps, double hostRefreshRate, {required bool dataSaver}) {
    if (dataSaver) return 30;
    final hostMax = hostRefreshRate >= 110
        ? 120
        : hostRefreshRate >= 82
            ? 90
            : 60;
    final clamped = desiredFps.clamp(30, hostMax);
    if (clamped >= 110) return 120;
    if (clamped >= 82) return 90;
    if (clamped >= 45) return 60;
    return 30;
  }

  Future<void> _negotiateWebRtc() async {
    final display = _activeDisplay;
    if (display == null) return;

    // Default to H.264 on Flutter/Android WebRTC where hardware AVC decode is
    // universally reliable; only request H.265 when explicitly selected.
    final wantHevc = _prefs.codec == VideoCodecPreference.h265 &&
        (_hostStatus?.codecs.contains('H265') ?? false);

    debugPrint(
      '[TailRemote] [webrtc-offer] creating SDP offer audio=${_prefs.audio} codec=${_prefs.codec.apiValue}',
    );
    // Use the exact localDescription SDP returned by the transport without
    // re-mutating it, so the host answer always matches localDescription.
    final offerSdp = await _transport.createOfferSdp(
      audio: _prefs.audio,
      preferHevc: wantHevc,
    );
    final analysis = SdpOptimizer.optimizeOffer(offerSdp);

    final targetFps = _quantizeFrameRate(
      _prefs.fps,
      display.refreshRate,
      dataSaver: _prefs.dataSaver,
    );
    final supportsHdr =
        wantHevc && display.hdr && !_prefs.dataSaver && analysis.supportsMain10Hdr;
    final hostPortrait = display.pixelHeight > display.pixelWidth;
    final longCap = _prefs.dataSaver ? 1920 : 3840;
    final shortCap = _prefs.dataSaver ? 1080 : 2160;
    final maxWidth = hostPortrait ? shortCap : longCap;
    final maxHeight = hostPortrait ? longCap : shortCap;

    final effectiveCodec = wantHevc && analysis.hasHevc ? 'H265' : 'H264';
    debugPrint(
      '[TailRemote] [webrtc-offer] POST /api/offer displayID=${display.id} fps=$targetFps codec=$effectiveCodec max=${maxWidth}x$maxHeight hdr=$supportsHdr sdpLen=${offerSdp.length}',
    );
    final answer = await _api.createOffer(
      sdp: offerSdp,
      displayId: display.id,
      fps: targetFps,
      audio: _prefs.audio,
      dataSaver: _prefs.dataSaver,
      codec: effectiveCodec,
      preferredCodec: effectiveCodec,
      hevcLevel: effectiveCodec == 'H265' ? analysis.hevcLevel : null,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      hdr: supportsHdr,
    );
    debugPrint(
      '[TailRemote] [webrtc-offer] answer received sessionID=${answer.sessionId} sdpLen=${answer.sdp.length}',
    );
    _sessionId = answer.sessionId;
    await _transport.applyAnswerSdp(answer.sdp);
    _transport.sendControlText('video-ready');
    _phase = ConnectionPhase.connected;
    _statusMessage = null;
    _safeNotify();
  }

  Future<void> _startHostApprovalPolling() async {
    try {
      final info = await _api.getAuthInfo();
      if (!info.supportsApproval || _disposed) return;
      final req = await _api.requestHostApproval(viewerName: 'TailRemote Flutter');
      if (req == null || _disposed) return;
      _pairingPending = true;
      _safeNotify();

      _pairPollTimer?.cancel();
      _pairPollTimer = Timer.periodic(const Duration(milliseconds: 1400), (timer) async {
        if (_disposed || _phase != ConnectionPhase.authRequired) {
          timer.cancel();
          return;
        }
        try {
          final approved = await _api.pollHostApproval(req.requestToken);
          if (approved) {
            timer.cancel();
            _pairingPending = false;
            await connect();
          }
        } on TailRemoteApiException catch (e) {
          timer.cancel();
          _pairingPending = false;
          _errorMessage = e.message;
          _safeNotify();
        }
      });
    } catch (_) {
      // Fall back silently to 6-character code entry.
    }
  }

  /// Submits a 6-character Direct Network pairing code (`POST /api/auth`).
  Future<void> submitAuthCode(String code) async {
    if (_authSubmitting) return;
    _authSubmitting = true;
    _errorMessage = null;
    _safeNotify();
    try {
      if (!profile.isDemo) {
        await _api.authenticateWithCode(code);
      }
      _pairPollTimer?.cancel();
      _pairingPending = false;
      await connect();
    } on TailRemoteApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Authentication failed: $e';
    } finally {
      _authSubmitting = false;
      _safeNotify();
    }
  }

  /// Submits a lock-screen unlock password (`POST /api/unlock`).
  Future<void> submitUnlockPassword(String password) async {
    if (_unlockSubmitting || password.isEmpty) return;
    _unlockSubmitting = true;
    _errorMessage = null;
    _safeNotify();
    try {
      if (!profile.isDemo) {
        await _api.unlockSession(password);
      }
      await connect();
    } on TailRemoteApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Unlock failed: $e';
    } finally {
      _unlockSubmitting = false;
      _safeNotify();
    }
  }

  /// Switches the active display without tearing down the session when supported.
  Future<void> selectDisplay(DisplayInfo display) async {
    if (_activeDisplay?.id == display.id) return;
    _activeDisplay = display;
    _safeNotify();

    if (profile.isDemo) {
      if (_transport is DemoRtcTransport) {
        _transport.updateQualityMode(dataSaver: _prefs.dataSaver, display: display);
      }
      showToast('Switched to ${display.name}');
      return;
    }

    if (_sessionId != null) {
      try {
        await _api.switchSessionDisplay(
          sessionId: _sessionId!,
          displayId: display.id,
        );
        showToast('Switched to ${display.name}');
      } catch (e) {
        showToast('Display switch failed: $e');
      }
    }
  }

  /// Creates a HiDPI virtual display (`POST /api/displays`).
  Future<void> createVirtualDisplay({
    int width = 1920,
    int height = 1080,
    bool hidpi = true,
  }) async {
    if (profile.isDemo) {
      final count = (_hostStatus?.displays.where((d) => d.isVirtual).length ?? 0) + 1;
      final created = DisplayInfo(
        id: 'demo-virtual-$count',
        name: 'Virtual Display $count',
        width: width,
        height: height,
        pixelWidth: hidpi ? width * 2 : width,
        pixelHeight: hidpi ? height * 2 : height,
        refreshRate: 60,
        isVirtual: true,
      );
      final updated = [...?_hostStatus?.displays, created];
      _hostStatus = _hostStatus?.copyWith(displays: updated);
      await selectDisplay(created);
      return;
    }

    try {
      final created = await _api.createVirtualDisplay(
        width: width,
        height: height,
        hidpi: hidpi,
      );
      final updated = [...?_hostStatus?.displays, created];
      _hostStatus = _hostStatus?.copyWith(displays: updated);
      await selectDisplay(created);
    } catch (e) {
      showToast('Could not create virtual display: $e');
    }
  }

  /// Removes a virtual display (`DELETE /api/displays/:id`).
  Future<void> removeVirtualDisplay(DisplayInfo display) async {
    if (!display.isVirtual) return;
    if (!profile.isDemo) {
      try {
        await _api.removeVirtualDisplay(display.id);
      } catch (e) {
        showToast('Could not remove display: $e');
        return;
      }
    }

    final remaining = (_hostStatus?.displays ?? const [])
        .where((d) => d.id != display.id)
        .toList();
    _hostStatus = _hostStatus?.copyWith(displays: remaining);
    if (_activeDisplay?.id == display.id && remaining.isNotEmpty) {
      _activeDisplay = remaining.first;
    }
    showToast('Removed ${display.name}');
    _safeNotify();
  }

  /// Matches the active display resolution to the viewer's viewport (`POST /api/displays/:id/mode`).
  Future<void> matchViewerResolution({
    required int width,
    required int height,
    bool hidpi = true,
  }) async {
    final current = _activeDisplay;
    if (current == null) return;

    final clampedW = width.clamp(800, 3840);
    final clampedH = height.clamp(600, 2160);

    if (profile.isDemo) {
      final updated = current.copyWith(
        width: clampedW,
        height: clampedH,
        pixelWidth: hidpi ? clampedW * 2 : clampedW,
        pixelHeight: hidpi ? clampedH * 2 : clampedH,
      );
      final list = (_hostStatus?.displays ?? const [])
          .map((d) => d.id == current.id ? updated : d)
          .toList();
      _hostStatus = _hostStatus?.copyWith(displays: list);
      _activeDisplay = updated;
      showToast('Matched display to $clampedW × $clampedH ${hidpi ? "2×" : "1×"}');
      _safeNotify();
      return;
    }

    try {
      final updated = await _api.setDisplayMode(
        displayId: current.id,
        width: clampedW,
        height: clampedH,
        hidpi: hidpi,
      );
      final list = (_hostStatus?.displays ?? const [])
          .map((d) => d.id == current.id ? updated : d)
          .toList();
      _hostStatus = _hostStatus?.copyWith(displays: list);
      _activeDisplay = updated;
      showToast('Matched display to ${updated.width} × ${updated.height}');
      _safeNotify();
    } catch (e) {
      showToast('Resolution match failed: $e');
    }
  }

  /// Toggles `Maxxing` (`dataSaver = false`) vs `Data Saver` (`dataSaver = true`).
  Future<void> setDataSaver(bool enabled) async {
    if (_prefs.dataSaver == enabled) return;
    final display = _activeDisplay;
    final fps = enabled ? 30 : (_prefs.fps == 30 ? 60 : _prefs.fps);
    _prefs = _prefs.copyWith(dataSaver: enabled, fps: fps);
    _safeNotify();

    if (profile.isDemo && _transport is DemoRtcTransport && display != null) {
      _transport.updateQualityMode(dataSaver: enabled, display: display);
      showToast(enabled ? 'Switched to Data Saver (30 fps)' : 'Switched to Maxxing ($fps fps)');
      return;
    }

    if (_sessionId != null) {
      try {
        await _api.updateStream(
          sessionId: _sessionId!,
          fps: fps,
          dataSaver: enabled,
        );
      } catch (e) {
        showToast('Failed to update stream mode: $e');
      }
    }
  }

  /// Updates target frame rate (`30`, `60`, or `120`) live.
  Future<void> setTargetFps(int fps) async {
    final display = _activeDisplay;
    final quantized = _quantizeFrameRate(
      fps,
      display?.refreshRate ?? 120,
      dataSaver: false,
    );
    if (_prefs.fps == quantized && !_prefs.dataSaver) return;
    _prefs = _prefs.copyWith(fps: quantized, dataSaver: false);
    _safeNotify();

    if (profile.isDemo && _transport is DemoRtcTransport && display != null) {
      _transport.updateQualityMode(dataSaver: false, display: display);
      showToast('Target FPS set to $quantized fps');
      return;
    }

    if (_sessionId != null) {
      try {
        await _api.updateStream(
          sessionId: _sessionId!,
          fps: quantized,
          dataSaver: false,
        );
        showToast('Stream updated to $quantized fps');
      } catch (e) {
        showToast('Failed to change FPS: $e');
      }
    }
  }

  void toggleAudio() {
    _prefs = _prefs.copyWith(audio: !_prefs.audio);
    _safeNotify();
  }

  void setShowHud(bool value) {
    _prefs = _prefs.copyWith(showHud: value);
    _safeNotify();
  }

  void setSwapCtrlCmd(bool value) {
    _prefs = _prefs.copyWith(swapCtrlCmd: value);
    _safeNotify();
  }

  void setTouchMode(TouchInputMode mode) {
    _prefs = _prefs.copyWith(touchMode: mode);
    _safeNotify();
  }

  void setCursorSize(CursorSize size) {
    _prefs = _prefs.copyWith(cursorSize: size);
    _pingSequence++;
    _safeNotify();
  }

  void setMagnifierEnabled(bool enabled) {
    _prefs = _prefs.copyWith(magnifierEnabled: enabled);
    showToast(enabled ? 'Cursor Magnifier ON' : 'Cursor Magnifier OFF');
    _safeNotify();
  }

  void locateCursor() {
    _pingSequence++;
    _safeNotify();
  }

  void toggleToolbarPinned() {
    _prefs = _prefs.copyWith(toolbarPinned: !_prefs.toolbarPinned);
    _safeNotify();
  }

  // --- Binary Input Dispatch (WireCodec 0x01..0x08) ---

  int _nextSeq() {
    _pointerSeq = (_pointerSeq + 1) & 0xffffffff;
    if (_pointerSeq == 0) _pointerSeq = 1;
    return _pointerSeq;
  }

  void _recordInput(String summary) {
    _packetsSent++;
    _recentInputLog.insert(0, summary);
    if (_recentInputLog.length > 8) {
      _recentInputLog.removeLast();
    }
  }

  void sendPointerMove(Offset normalized, {int modifiers = 0, bool dragging = false}) {
    _cursorPosition = Offset(
      normalized.dx.clamp(0.0, 1.0),
      normalized.dy.clamp(0.0, 1.0),
    );
    final frame = WireCodec.encodeMouseMove(
      x: _cursorPosition.dx,
      y: _cursorPosition.dy,
      modifiers: modifiers,
      seq: _nextSeq(),
    );
    _transport.sendInputBinary(frame, unreliable: !dragging);
    _packetsSent++;
    _safeNotify();
  }

  void sendMouseButton({
    required bool down,
    required int button,
    Offset? normalized,
    int modifiers = 0,
  }) {
    final pos = normalized ?? _cursorPosition;
    _cursorPosition = Offset(pos.dx.clamp(0.0, 1.0), pos.dy.clamp(0.0, 1.0));
    final frame = WireCodec.encodeMouseButton(
      down: down,
      button: button,
      x: _cursorPosition.dx,
      y: _cursorPosition.dy,
      modifiers: modifiers,
      seq: _nextSeq(),
    );
    _transport.sendInputBinary(frame);
    if (down) _clickSequence++;
    final btnName = switch (button) { 0 => 'Left', 1 => 'Middle', 2 => 'Right', _ => 'Btn$button' };
    _recordInput('$btnName ${down ? "down" : "up"} (${(_cursorPosition.dx * 100).round()}%, ${(_cursorPosition.dy * 100).round()}%)');
    _safeNotify();
  }

  void sendScroll({required double dx, required double dy, int modifiers = 0}) {
    final frame = WireCodec.encodeWheel(
      dx: dx,
      dy: dy,
      x: _cursorPosition.dx,
      y: _cursorPosition.dy,
      modifiers: modifiers,
    );
    _transport.sendInputBinary(frame);
    _recordInput('Scroll (${dx.round()}, ${dy.round()})');
    _safeNotify();
  }

  void sendKey({
    required String code,
    required bool down,
    int modifiers = 0,
    bool repeat = false,
  }) {
    final frame = WireCodec.encodeKey(
      down: down,
      code: code,
      modifiers: modifiers,
      repeat: repeat,
    );
    _transport.sendInputBinary(frame);
    if (down) {
      _recordInput('Key $code');
    }
    _safeNotify();
  }

  void sendText(String text) {
    if (text.isEmpty) return;
    final frame = WireCodec.encodeText(text);
    _transport.sendInputBinary(frame);
    _recordInput('Text "${text.length > 18 ? "${text.substring(0, 18)}…" : text}"');
    _safeNotify();
  }

  void sendCtrlAltDel() {
    _transport.sendControlText('sas');
    _recordInput('SAS (Ctrl+Alt+Del)');
    showToast('Sent Ctrl+Alt+Del');
  }

  // --- Clipboard & File Transfers ---

  Future<void> pushClipboard(String text) async {
    _remoteClipboard = text;
    if (!profile.isDemo) {
      try {
        await _api.pushClipboardText(text);
      } catch (e) {
        showToast('Clipboard sync failed: $e');
        return;
      }
    }
    showToast('Copied to remote clipboard');
    _safeNotify();
  }

  Future<void> pullClipboard() async {
    if (!profile.isDemo) {
      try {
        _remoteClipboard = await _api.fetchClipboardText();
      } catch (e) {
        showToast('Failed to read remote clipboard: $e');
        return;
      }
    }
    showToast('Synced remote clipboard');
    _safeNotify();
  }

  Future<void> enqueueUpload({
    required String fileName,
    required Uint8List bytes,
    required TransferDestination destination,
  }) async {
    final id = 'tr-${DateTime.now().millisecondsSinceEpoch}';
    final item = TransferItem(
      id: id,
      name: fileName,
      totalBytes: bytes.length,
      destination: destination,
      direction: TransferDirection.upload,
      status: TransferStatus.active,
    );
    _transfers.insert(0, item);
    _safeNotify();

    if (profile.isDemo) {
      for (final fraction in [0.35, 0.72, 1.0]) {
        await Future<void>.delayed(const Duration(milliseconds: 180));
        if (_disposed) return;
        _updateTransfer(
          id,
          (t) => t.copyWith(
            transferredBytes: (bytes.length * fraction).round(),
            status: fraction >= 1.0 ? TransferStatus.done : TransferStatus.active,
          ),
        );
      }
      showToast('Uploaded $fileName to ${destination.label}');
      return;
    }

    try {
      await _api.uploadFile(
        fileName: fileName,
        bytes: bytes,
        destination: destination,
        transferId: id,
      );
      _updateTransfer(
        id,
        (t) => t.copyWith(
          transferredBytes: bytes.length,
          status: TransferStatus.done,
        ),
      );
      showToast('Uploaded $fileName to ${destination.label}');
    } catch (e) {
      _updateTransfer(
        id,
        (t) => t.copyWith(
          status: TransferStatus.failed,
          error: e.toString(),
        ),
      );
    }
  }

  Future<void> sendQuickSampleFile(TransferDestination destination) {
    final payload = Uint8List.fromList(
      utf8.encode('TailRemote Flutter transfer sample @ ${DateTime.now().toIso8601String()}\n'),
    );
    return enqueueUpload(
      fileName: 'tailremote-note.txt',
      bytes: payload,
      destination: destination,
    );
  }

  void _updateTransfer(String id, TransferItem Function(TransferItem) transform) {
    final idx = _transfers.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    _transfers[idx] = transform(_transfers[idx]);
    _safeNotify();
  }

  void _handleHostControlMessage(HostControlMessage msg) {
    switch (msg) {
      case CursorEmbeddedMessage(:final embedded):
        _cursorEmbedded = embedded;
      case CursorShapeMessage(:final cursor):
        _cursorShape = cursor;
      case ClipboardTextMessage(:final text, :final fetch):
        if (text != null) {
          _remoteClipboard = text;
        } else if (fetch) {
          unawaited(pullClipboard());
        }
      case ClipboardFileMessage(:final files):
        for (final f in files) {
          _transfers.insert(
            0,
            TransferItem(
              id: 'dl-${f.token}',
              name: f.name,
              totalBytes: f.size,
              transferredBytes: f.size,
              direction: TransferDirection.download,
              status: TransferStatus.done,
              downloadToken: f.token,
            ),
          );
        }
        showToast('${files.length} file(s) ready from host clipboard');
      case SasResultMessage(:final ok):
        if (!ok) {
          showToast('Ctrl+Alt+Del requires the TailRemote unlock helper on Windows');
        }
      case ClipboardRichMessage():
        break;
      case HostUpdateMessage(:final update):
        _hostStatus = _hostStatus?.copyWith(update: update);
    }
    _safeNotify();
  }

  Future<void> disconnect() async {
    _pairPollTimer?.cancel();
    final id = _sessionId;
    _sessionId = null;
    await _transport.close();
    if (!profile.isDemo && id != null) {
      await _api.deleteSession(id);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pairPollTimer?.cancel();
    _toastTimer?.cancel();
    _hostMsgSub?.cancel();
    _statsSub?.cancel();
    unawaited(disconnect());
    _api.dispose();
    super.dispose();
  }
}
