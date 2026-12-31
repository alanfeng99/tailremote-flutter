import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tailremote_flutter/models/host_profile.dart';
import 'package:tailremote_flutter/models/session_stats.dart';
import 'package:tailremote_flutter/services/tailremote_api.dart';

void main() {
  test('TailRemoteApiClient sends Origin header, strips trailing slash, and preserves cookie', () async {
    String? seenCookie;
    String? seenOrigin;
    Uri? seenStatusUrl;
    final mock = MockClient((request) async {
      seenOrigin = request.headers['Origin'];
      if (request.url.path == '/api/auth') {
        return http.Response(
          jsonEncode({'ok': true}),
          200,
          headers: {'set-cookie': 'tr_session=abc123; HttpOnly; Path=/'},
        );
      }
      if (request.url.path == '/api/status') {
        seenCookie = request.headers['Cookie'];
        seenStatusUrl = request.url;
        return http.Response(
          jsonEncode({
            'name': 'Mac Studio',
            'platform': 'macos',
            'codecs': ['H265', 'H264'],
            'displays': [
              {
                'id': '1',
                'name': 'Studio Display',
                'width': 2560,
                'height': 1440,
                'pixelWidth': 5120,
                'pixelHeight': 2880,
                'refreshRate': 120,
                'primary': true,
                'hdr': true,
              },
            ],
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final api = TailRemoteApiClient(
      baseUri: Uri.parse('https://mac-studio.ts.net:7443/'),
      httpClient: mock,
    );

    await api.authenticateWithCode('AB12CD');
    final status = await api.getStatus();

    expect(seenOrigin, 'https://mac-studio.ts.net:7443');
    expect(seenStatusUrl.toString(), 'https://mac-studio.ts.net:7443/api/status');
    expect(seenCookie, 'tr_session=abc123');
    expect(status.name, 'Mac Studio');
    expect(status.platform, HostPlatform.macos);
    expect(status.displays, hasLength(1));
    expect(status.displays.first.scaleLabel, '2×');
    expect(status.displays.first.hdr, isTrue);
    api.dispose();
  });

  test('SessionStats formats Tailscale direct and DERP relay network paths', () {
    expect(SessionStats.formatNetworkPath('direct'), 'Direct P2P');
    expect(SessionStats.formatNetworkPath('peer-relay'), 'Peer Relay');
    expect(SessionStats.formatNetworkPath('relay:tok'), 'DERP (tok)');
    expect(SessionStats.formatNetworkPath('relay:'), 'DERP Relay');
  });
}
