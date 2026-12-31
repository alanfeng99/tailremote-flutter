import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tailremote_flutter/models/discovery_settings.dart';
import 'package:tailremote_flutter/models/host_profile.dart';
import 'package:tailremote_flutter/services/host_storage.dart';
import 'package:tailremote_flutter/services/peer_discovery_service.dart';
import 'package:tailremote_flutter/state/hosts_controller.dart';

void main() {
  group('PeerDiscoveryService parsing & URL normalization', () {
    test('normalizeSeedUri defaults to https and port 7443', () {
      expect(
        PeerDiscoveryService.normalizeSeedUri('mac-studio.tailnet.ts.net.'),
        Uri.parse('https://mac-studio.tailnet.ts.net:7443'),
      );
      expect(
        PeerDiscoveryService.normalizeSeedUri('100.64.1.10'),
        Uri.parse('https://100.64.1.10:7443'),
      );
      expect(
        PeerDiscoveryService.normalizeSeedUri('http://192.168.1.42'),
        Uri.parse('http://192.168.1.42:7444'),
      );
      expect(
        PeerDiscoveryService.normalizeSeedUri('https://box.ts.net:8443'),
        Uri.parse('https://box.ts.net:8443'),
      );
    });

    test('parseSeedPeersJson parses /api/peers array cleanly', () {
      final payload = jsonEncode([
        {
          'id': 'node-1',
          'name': 'Mac Studio',
          'dns': 'mac-studio.tailnet.ts.net.',
          'os': 'macOS',
          'url': 'https://mac-studio.tailnet.ts.net:7443',
          'available': true,
          'latencyMs': 9,
          'networkPath': 'direct',
          'mac': 'AA:BB:CC:DD:EE:FF',
        },
        {
          'id': 'node-2',
          'name': 'Gaming PC',
          'dns': 'gaming-pc.tailnet.ts.net',
          'os': 'windows',
          'available': false,
        },
      ]);

      final peers = PeerDiscoveryService.parseSeedPeersJson(payload);
      expect(peers, hasLength(2));
      expect(peers[0].name, 'Mac Studio');
      expect(peers[0].address, 'mac-studio.tailnet.ts.net');
      expect(peers[0].port, 7443);
      expect(peers[0].platform, HostPlatform.macos);
      expect(peers[0].online, isTrue);
      expect(peers[0].tailRemoteReady, isTrue);
      expect(peers[0].latencyMs, 9);
      expect(peers[0].macAddress, 'AA:BB:CC:DD:EE:FF');
      expect(peers[0].source, HostSource.seedPeer);

      expect(peers[1].name, 'Gaming PC');
      expect(peers[1].platform, HostPlatform.windows);
      expect(peers[1].online, isFalse);
      expect(peers[1].tailRemoteReady, isFalse);
    });

    test('parseTailscaleDevicesJson filters desktop devices and extracts DNS/IP', () {
      final payload = jsonEncode({
        'devices': [
          {
            'id': '101',
            'nodeId': 'n101',
            'hostname': 'studio-mac',
            'name': 'studio-mac.tailnet.ts.net.',
            'os': 'macOS',
            'addresses': ['100.64.0.2', 'fd7a:115c:a1e0::2'],
            'connectedToControl': true,
          },
          {
            'id': '102',
            'nodeId': 'n102',
            'hostname': 'galaxy-s24',
            'name': 'galaxy-s24.tailnet.ts.net.',
            'os': 'android',
            'addresses': ['100.64.0.9'],
            'connectedToControl': true,
          },
          {
            'id': '103',
            'nodeId': 'n103',
            'hostname': 'dev-linux',
            'name': 'dev-linux.tailnet.ts.net',
            'os': 'linux',
            'addresses': ['100.64.0.5'],
            'connectedToControl': false,
          },
        ],
      });

      final hosts = PeerDiscoveryService.parseTailscaleDevicesJson(payload);
      expect(hosts, hasLength(2));
      expect(hosts[0].name, 'studio-mac');
      expect(hosts[0].address, 'studio-mac.tailnet.ts.net');
      expect(hosts[0].tailscaleIp, '100.64.0.2');
      expect(hosts[0].platform, HostPlatform.macos);
      expect(hosts[0].online, isTrue);
      expect(hosts[0].source, HostSource.tailscaleApi);

      expect(hosts[1].name, 'dev-linux');
      expect(hosts[1].platform, HostPlatform.linux);
      expect(hosts[1].online, isFalse);
    });

    test('mergeHostLists deduplicates by normalized host:port and preserves manual names', () {
      const manual = HostProfile(
        id: 'manual-1',
        name: 'My Custom Mac Name',
        address: 'mac-studio.tailnet.ts.net.',
        port: 7443,
        platform: HostPlatform.unknown,
        source: HostSource.manual,
      );
      const discovered = HostProfile(
        id: 'seed-node-1',
        name: 'mac-studio',
        address: 'mac-studio.tailnet.ts.net',
        port: 7443,
        platform: HostPlatform.macos,
        source: HostSource.seedPeer,
        online: true,
        tailRemoteReady: true,
        latencyMs: 7,
        macAddress: '11:22:33:44:55:66',
      );
      const second = HostProfile(
        id: 'ts-n2',
        name: 'dev-box',
        address: 'dev-box.tailnet.ts.net',
        port: 7443,
        platform: HostPlatform.linux,
        source: HostSource.tailscaleApi,
        online: false,
      );

      final merged = PeerDiscoveryService.mergeHostLists(
        [manual],
        [discovered, second],
      );

      expect(merged, hasLength(2));
      expect(merged[0].id, 'manual-1');
      expect(merged[0].name, 'My Custom Mac Name');
      expect(merged[0].platform, HostPlatform.macos);
      expect(merged[0].online, isTrue);
      expect(merged[0].tailRemoteReady, isTrue);
      expect(merged[0].latencyMs, 7);
      expect(merged[0].macAddress, '11:22:33:44:55:66');
      expect(merged[1].name, 'dev-box');
    });
  });

  group('PeerDiscoveryService HTTP flows', () {
    test('discoverFromSeedHost queries /api/peers and probes /api/device', () async {
      final mock = MockClient((req) async {
        if (req.url.path == '/api/peers') {
          return http.Response(
            jsonEncode([
              {
                'id': 'p1',
                'name': 'Workstation',
                'dns': 'workstation.tailnet.ts.net',
                'os': 'windows',
                'url': 'https://workstation.tailnet.ts.net:7443',
                'available': true,
              },
            ]),
            200,
          );
        }
        if (req.url.path == '/api/device') {
          return http.Response(
            jsonEncode({
              'service': 'tailremote',
              'name': req.url.host == 'seed.tailnet.ts.net'
                  ? 'Seed Mac'
                  : 'Workstation',
              'viewing': false,
              'lan': [
                {'mac': 'AA:BB:CC:11:22:33'},
              ],
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final service = PeerDiscoveryService(httpClient: mock);
      final peers = await service.discoverFromSeedHost('seed.tailnet.ts.net');

      expect(peers, hasLength(2));
      expect(peers.any((p) => p.address == 'seed.tailnet.ts.net' && p.tailRemoteReady), isTrue);
      expect(peers.any((p) => p.address == 'workstation.tailnet.ts.net' && p.macAddress == 'AA:BB:CC:11:22:33'), isTrue);
      service.dispose();
    });

    test('discoverFromSeedHost handles trailing slash URL and exact real macOS /api/device + /api/peers payloads', () async {
      final seenUrls = <String>[];
      final mock = MockClient((req) async {
        seenUrls.add(req.url.toString());
        if (req.url.path == '/api/peers') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode([
                {
                  'deviceId': '11111111-2222-3333-4444-555555555555',
                  'canWake': true,
                  'viewing': false,
                  'subnet': '192.168.68.0/24',
                  'networkPath': 'direct',
                  'latencyMs': 35,
                  'deviceType': 'laptop',
                  'mac': '38:F9:D3:25:3B:18',
                  'url': 'https://athena-macbook-air.tail629bd9.ts.net:7443',
                  'available': true,
                  'name': 'Athena的 MacBook Air',
                  'os': 'macOS',
                  'id': 'n37bXWWQe911CNTRL',
                  'lastSeen': '2026-12-31T08:20:00.1Z',
                  'broadcast': '192.168.68.255',
                  'dns': 'athena-macbook-air.tail629bd9.ts.net',
                },
              ]),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/device') {
          final isAlan = req.url.host == 'alanmacbook-pro.tail629bd9.ts.net';
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'deviceType': 'laptop',
                'lan': [
                  {
                    'broadcast': '192.168.68.255',
                    'mac': isAlan ? '5A:24:D8:9A:EE:75' : '38:F9:D3:25:3B:18',
                    'subnet': '192.168.68.0/24',
                    'ip': isAlan ? '192.168.68.105' : '192.168.68.106',
                  },
                ],
                'name': isAlan ? 'Alan的MacBook Pro' : 'Athena的 MacBook Air',
                'deviceId': '301e7ec4-beb3-4ef8-8dd5-c545fc10b1b0',
                'viewing': false,
                'service': 'tailremote',
              }),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not found', 404);
      });

      final service = PeerDiscoveryService(httpClient: mock);
      final peers = await service.discoverFromSeedHost(
        'https://alanmacbook-pro.tail629bd9.ts.net:7443/',
      );

      expect(
        seenUrls.contains(
          'https://alanmacbook-pro.tail629bd9.ts.net:7443/api/peers?refresh=1',
        ),
        isTrue,
      );
      expect(seenUrls.any((u) => u.contains('//api/')), isFalse);
      expect(peers, hasLength(2));
      final alan = peers.firstWhere(
        (p) => p.address == 'alanmacbook-pro.tail629bd9.ts.net',
      );
      final athena = peers.firstWhere(
        (p) => p.address == 'athena-macbook-air.tail629bd9.ts.net',
      );
      expect(alan.name, 'Alan的MacBook Pro');
      expect(alan.macAddress, '5A:24:D8:9A:EE:75');
      expect(alan.tailRemoteReady, isTrue);
      expect(athena.name, 'Athena的 MacBook Air');
      expect(athena.macAddress, '38:F9:D3:25:3B:18');
      expect(athena.latencyMs, isNotNull);
      expect(athena.networkPath, 'direct');
      service.dispose();
    });

    test('discoverFromTailscaleApi sends Bearer auth and handles 401 cleanly', () async {
      String? authHeader;
      final mock = MockClient((req) async {
        if (req.url.host == 'api.tailscale.com') {
          authHeader = req.headers['Authorization'];
          if (authHeader == 'Bearer valid-key') {
            return http.Response(
              jsonEncode({
                'devices': [
                  {
                    'nodeId': 'abc',
                    'hostname': 'macbook',
                    'name': 'macbook.tailnet.ts.net.',
                    'os': 'macOS',
                    'addresses': ['100.64.0.12'],
                    'connectedToControl': true,
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('Unauthorized', 401);
        }
        if (req.url.path == '/api/device') {
          return http.Response(
            jsonEncode({'service': 'tailremote', 'name': 'MacBook Pro'}),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final service = PeerDiscoveryService(httpClient: mock);

      await expectLater(
        service.discoverFromTailscaleApi(apiKey: 'bad-key', probeDevices: false),
        throwsA(
          isA<DiscoveryException>()
              .having((e) => e.statusCode, 'statusCode', 401),
        ),
      );

      final hosts = await service.discoverFromTailscaleApi(
        apiKey: 'valid-key',
        tailnet: '-',
      );
      expect(authHeader, 'Bearer valid-key');
      expect(hosts, hasLength(1));
      expect(hosts.first.tailRemoteReady, isTrue);
      expect(hosts.first.name, 'MacBook Pro');
      service.dispose();
    });
  });

  group('HostStorage & HostsController persistence', () {
    test('persists saved hosts, discovered peers, and discovery settings across restarts', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = HostStorage(preferences: prefs);

      final mock = MockClient((req) async {
        if (req.url.path == '/api/peers') {
          return http.Response(
            jsonEncode([
              {
                'id': 'p1',
                'name': 'Studio Mac',
                'dns': 'studio.tailnet.ts.net',
                'os': 'macOS',
                'available': true,
              },
            ]),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final controller1 = HostsController(
        storage: storage,
        discoveryService: PeerDiscoveryService(httpClient: mock),
        autoLoad: false,
      );
      await controller1.initialize();

      await controller1.saveHost(
        const HostProfile(
          id: 'm1',
          name: 'Home Linux',
          address: '192.168.1.50',
          port: 7444,
          useHttps: false,
          mode: ConnectionMode.directLan,
          platform: HostPlatform.linux,
        ),
      );
      await controller1.updateDiscoverySettings(
        const DiscoverySettings(
          seedHostUrl: 'seed.tailnet.ts.net',
          tailnet: 'example.com',
          tailscaleApiKey: 'tskey-api-secret',
        ),
      );
      await controller1.discoverPeers(
        useSeed: true,
        useCloudApi: false,
        probeDevices: false,
      );

      // Re-instantiate controller from the same SharedPreferences to verify persistence
      final controller2 = HostsController(
        storage: HostStorage(preferences: prefs),
        autoLoad: false,
      );
      await controller2.initialize();

      expect(controller2.hosts, hasLength(2));
      expect(controller2.hosts.any((h) => h.name == 'Home Linux'), isTrue);
      expect(controller2.hosts.any((h) => h.name == 'Studio Mac'), isTrue);
      expect(controller2.discoverySettings.seedHostUrl, 'seed.tailnet.ts.net');
      expect(controller2.discoverySettings.tailnet, 'example.com');
      expect(controller2.discoverySettings.tailscaleApiKey, 'tskey-api-secret');
      // Verify API key is never exposed in toString()
      expect(
        controller2.discoverySettings.toString().contains('tskey-api-secret'),
        isFalse,
      );

      // Verify Recent Connections & Pinning persist across restarts
      final quickHost = controller2.parseQuickConnect(
        'https://alanmacbook-pro.tail629bd9.ts.net:7443/',
      );
      await controller2.markConnected(quickHost);
      await controller2.togglePinHost(quickHost);

      final controller3 = HostsController(
        storage: HostStorage(preferences: prefs),
        autoLoad: false,
      );
      await controller3.initialize();

      expect(controller3.recentHosts, hasLength(1));
      expect(
        controller3.recentHosts.first.address,
        'alanmacbook-pro.tail629bd9.ts.net',
      );
      expect(controller3.pinnedHosts, hasLength(1));
      expect(controller3.hosts.first.pinned, isTrue);

      controller1.dispose();
      controller2.dispose();
      controller3.dispose();
    });
  });
}
