import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/host_status.dart';
import '../models/transfer_item.dart';
import 'magic_dns_http_client.dart';

class TailRemoteApiException implements Exception {
  const TailRemoteApiException({
    required this.message,
    this.statusCode,
    this.code,
    this.authRequired = false,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final bool authRequired;

  @override
  String toString() => 'TailRemoteApiException($statusCode, $code): $message';
}

class AuthInfo {
  const AuthInfo({required this.methods});
  final List<String> methods;
  bool get supportsApproval => methods.contains('approval');
  bool get supportsCode => methods.contains('code');
}

class PairRequestResult {
  const PairRequestResult({
    required this.requestToken,
    required this.expiresInSeconds,
  });
  final String requestToken;
  final int expiresInSeconds;
}

class OfferAnswer {
  const OfferAnswer({
    required this.sessionId,
    required this.sdp,
  });
  final String sessionId;
  final String sdp;
}

/// HTTP client implementing TailRemote's `TailHTTP` signaling & control API.
class TailRemoteApiClient {
  TailRemoteApiClient({
    required Uri baseUri,
    http.Client? httpClient,
    this.clientId = 'tailremote-flutter-client',
    this.requestTimeout = const Duration(seconds: 8),
  })  : baseUri = _normalizeBaseUri(baseUri),
        _http = httpClient ?? createMagicDnsHttpClient();

  final Uri baseUri;
  final http.Client _http;
  final String clientId;
  final Duration requestTimeout;
  String? _sessionCookie;

  static Uri _normalizeBaseUri(Uri uri) {
    var host = uri.host;
    while (host.endsWith('.')) {
      host = host.substring(0, host.length - 1);
    }
    return Uri(
      scheme: uri.scheme.isEmpty ? 'https' : uri.scheme,
      host: host,
      port: uri.hasPort ? uri.port : (uri.scheme == 'http' ? 7444 : 7443),
    );
  }

  Uri resolve(String path, [Map<String, String>? queryParameters]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return baseUri.replace(
      path: normalizedPath,
      queryParameters: queryParameters,
    );
  }

  Map<String, String> _headers({bool json = false, Map<String, String>? extra}) {
    return {
      // TailHTTP requires a matching Origin header on mutating API requests (CSRF protection).
      'Origin': baseUri.origin,
      if (json) 'Content-Type': 'application/json',
      'Cookie': ?_sessionCookie,
      ...?extra,
    };
  }

  void _captureCookie(http.Response response) {
    final setCookie = response.headers['set-cookie'];
    if (setCookie != null && setCookie.isNotEmpty) {
      _sessionCookie = setCookie.split(';').first.trim();
    }
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = resolve(path);
    late http.Response response;
    final headers = _headers(json: body != null);
    final encoded = body != null ? jsonEncode(body) : null;

    switch (method) {
      case 'GET':
        response = await _http.get(uri, headers: headers).timeout(requestTimeout);
      case 'POST':
        response = await _http
            .post(uri, headers: headers, body: encoded)
            .timeout(requestTimeout);
      case 'DELETE':
        response =
            await _http.delete(uri, headers: headers).timeout(requestTimeout);
      default:
        throw UnsupportedError('Unsupported HTTP method: $method');
    }

    _captureCookie(response);

    Map<String, dynamic> data = const {};
    final responseBody = response.bodyBytes.isEmpty
        ? ''
        : utf8.decode(response.bodyBytes, allowMalformed: true);
    if (responseBody.isNotEmpty) {
      try {
        final decoded = jsonDecode(responseBody);
        if (decoded is Map<String, dynamic>) {
          data = decoded;
        }
      } catch (_) {
        if (response.statusCode >= 400) {
          throw TailRemoteApiException(
            message: 'Unexpected response (HTTP ${response.statusCode})',
            statusCode: response.statusCode,
          );
        }
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TailRemoteApiException(
        message: (data['error'] as String?)?.trim().isNotEmpty == true
            ? (data['error'] as String).trim()
            : 'HTTP ${response.statusCode}',
        statusCode: response.statusCode,
        code: data['code']?.toString(),
        authRequired: data['authRequired'] == true || response.statusCode == 401,
      );
    }

    return data;
  }

  /// `GET /api/status`
  Future<HostStatus> getStatus() async {
    final data = await _requestJson('GET', '/api/status');
    return HostStatus.fromJson(data);
  }

  /// `GET /api/auth-info`
  Future<AuthInfo> getAuthInfo() async {
    final data = await _requestJson('GET', '/api/auth-info');
    final methods = (data['methods'] as List?)?.map((e) => e.toString()).toList() ??
        const <String>['code'];
    return AuthInfo(methods: methods);
  }

  /// `POST /api/auth` with 6-character Direct mode code.
  Future<void> authenticateWithCode(String code) async {
    await _requestJson('POST', '/api/auth', body: {
      'method': 'code',
      'code': code.trim().toUpperCase(),
    });
  }

  /// `POST /api/pair-request` for one-tap host approval.
  Future<PairRequestResult?> requestHostApproval({
    required String viewerName,
    String platform = 'flutter',
  }) async {
    final response = await _http.post(
      resolve('/api/pair-request'),
      headers: _headers(json: true),
      body: jsonEncode({'name': viewerName, 'platform': platform}),
    );
    _captureCookie(response);
    if (response.statusCode == 202) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return PairRequestResult(
        requestToken: (data['request'] ?? '').toString(),
        expiresInSeconds: (data['expiresIn'] as num?)?.toInt() ?? 60,
      );
    }
    if (response.statusCode == 403) {
      throw const TailRemoteApiException(
        message: 'Connection denied by host',
        statusCode: 403,
      );
    }
    return null;
  }

  /// `POST /api/pair-result` polling helper. Returns `true` when approved, `false` if pending.
  Future<bool> pollHostApproval(String requestToken) async {
    final response = await _http.post(
      resolve('/api/pair-result'),
      headers: _headers(json: true),
      body: jsonEncode({'request': requestToken}),
    );
    _captureCookie(response);
    if (response.statusCode == 200) return true;
    if (response.statusCode == 202 || response.statusCode == 429) return false;
    throw TailRemoteApiException(
      message: response.statusCode == 403
          ? 'Pairing request denied by host'
          : 'Pairing failed (HTTP ${response.statusCode})',
      statusCode: response.statusCode,
    );
  }

  /// `POST /api/unlock` to unlock a locked host session.
  Future<void> unlockSession(String password) async {
    await _requestJson('POST', '/api/unlock', body: {'password': password});
  }

  /// Builds the `POST /api/offer` JSON payload matching `HostControllerRoutes.parseOffer`.
  static Map<String, dynamic> buildOfferPayload({
    required String sdp,
    required String displayId,
    required int fps,
    required bool audio,
    required bool dataSaver,
    required String clientId,
    String? codec,
    String? preferredCodec,
    int? hevcLevel,
    int? maxWidth,
    int? maxHeight,
    bool hdr = false,
    bool switchDirection = false,
  }) {
    return <String, dynamic>{
      'sdp': sdp,
      'displayID': displayId,
      'fps': fps,
      'audio': audio,
      'showCursor': false,
      'clientId': clientId,
      'dataSaver': dataSaver,
      if (codec != null && codec != 'auto') 'codec': codec,
      if (preferredCodec != null && preferredCodec.isNotEmpty)
        'preferredCodec': preferredCodec,
      if (hevcLevel != null && hevcLevel >= 90) 'hevcLevel': hevcLevel,
      if (maxWidth != null && maxWidth > 0) 'maxWidth': maxWidth,
      if (maxHeight != null && maxHeight > 0) 'maxHeight': maxHeight,
      if (hdr && !dataSaver) 'hdr': true,
      if (switchDirection) 'switchDirection': true,
    };
  }

  /// `POST /api/offer` to negotiate a WebRTC session.
  Future<OfferAnswer> createOffer({
    required String sdp,
    required String displayId,
    required int fps,
    required bool audio,
    required bool dataSaver,
    String? codec,
    String? preferredCodec,
    int? hevcLevel,
    int? maxWidth,
    int? maxHeight,
    bool hdr = false,
    bool switchDirection = false,
  }) async {
    final payload = buildOfferPayload(
      sdp: sdp,
      displayId: displayId,
      fps: fps,
      audio: audio,
      dataSaver: dataSaver,
      clientId: clientId,
      codec: codec,
      preferredCodec: preferredCodec,
      hevcLevel: hevcLevel,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      hdr: hdr,
      switchDirection: switchDirection,
    );
    final data = await _requestJson('POST', '/api/offer', body: payload);
    return OfferAnswer(
      sessionId: (data['sessionID'] ?? '').toString(),
      sdp: (data['sdp'] ?? '').toString(),
    );
  }

  /// `DELETE /api/sessions/:id`
  Future<void> deleteSession(String sessionId) async {
    try {
      await _requestJson('DELETE', '/api/sessions/${Uri.encodeComponent(sessionId)}');
    } catch (_) {
      // Best-effort teardown.
    }
  }

  /// `POST /api/sessions/:id/stream`
  Future<void> updateStream({
    required String sessionId,
    required int fps,
    required bool dataSaver,
  }) async {
    await _requestJson(
      'POST',
      '/api/sessions/${Uri.encodeComponent(sessionId)}/stream',
      body: {'fps': fps, 'dataSaver': dataSaver},
    );
  }

  /// `POST /api/sessions/:id/display`
  Future<void> switchSessionDisplay({
    required String sessionId,
    required String displayId,
  }) async {
    await _requestJson(
      'POST',
      '/api/sessions/${Uri.encodeComponent(sessionId)}/display',
      body: {'displayID': displayId},
    );
  }

  /// `GET /api/sessions/:id/stats`
  Future<Map<String, dynamic>> getSessionStats(String sessionId) async {
    return _requestJson('GET', '/api/sessions/${Uri.encodeComponent(sessionId)}/stats');
  }

  /// `POST /api/displays` — create a virtual display.
  Future<DisplayInfo> createVirtualDisplay({
    required int width,
    required int height,
    bool hidpi = true,
  }) async {
    final data = await _requestJson('POST', '/api/displays', body: {
      'width': width,
      'height': height,
      'hidpi': hidpi,
    });
    return DisplayInfo.fromJson(data);
  }

  /// `DELETE /api/displays/:id` — remove a virtual display.
  Future<void> removeVirtualDisplay(String displayId) async {
    await _requestJson('DELETE', '/api/displays/${Uri.encodeComponent(displayId)}');
  }

  /// `POST /api/displays/:id/mode` — match viewer resolution / scaling.
  Future<DisplayInfo> setDisplayMode({
    required String displayId,
    required int width,
    required int height,
    bool hidpi = true,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/displays/${Uri.encodeComponent(displayId)}/mode',
      body: {'width': width, 'height': height, 'hidpi': hidpi},
    );
    return DisplayInfo.fromJson(data);
  }

  /// `GET /api/clipboard`
  Future<String> fetchClipboardText() async {
    final data = await _requestJson('GET', '/api/clipboard');
    return (data['text'] ?? '').toString();
  }

  /// `POST /api/clipboard`
  Future<void> pushClipboardText(String text) async {
    await _requestJson('POST', '/api/clipboard', body: {'text': text});
  }

  /// `POST /api/files/upload`
  Future<Map<String, dynamic>> uploadFile({
    required String fileName,
    required Uint8List bytes,
    required TransferDestination destination,
    required String transferId,
  }) async {
    final response = await _http.post(
      resolve('/api/files/upload'),
      headers: _headers(extra: {
        'X-Filename': Uri.encodeComponent(fileName),
        'X-Destination': destination.apiValue,
        'X-Transfer-Id': transferId,
      }),
      body: bytes,
    );
    _captureCookie(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TailRemoteApiException(
        message: 'Upload failed (HTTP ${response.statusCode})',
        statusCode: response.statusCode,
      );
    }
    return response.body.isNotEmpty
        ? jsonDecode(response.body) as Map<String, dynamic>
        : {'name': fileName};
  }

  /// Download URL for a file token received via `BIN_CLIPBOARD_FILE (0x13)`.
  Uri buildDownloadUri(String token) {
    return resolve('/api/files/download', {'token': token});
  }

  /// `POST /api/update/install`
  Future<HostUpdateInfo?> installHostUpdate() async {
    final data = await _requestJson('POST', '/api/update/install');
    final raw = data['update'];
    return raw is Map<String, dynamic> ? HostUpdateInfo.fromJson(raw) : null;
  }

  void dispose() {
    _http.close();
  }
}
