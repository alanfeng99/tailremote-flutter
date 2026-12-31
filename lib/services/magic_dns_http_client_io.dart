import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'magic_dns_codec.dart';

class _CachedDnsEntry {
  const _CachedDnsEntry({
    required this.address,
    required this.expiresAt,
  });

  final InternetAddress address;
  final DateTime expiresAt;
}

/// Resolves Tailscale MagicDNS hostnames (`*.ts.net`) directly against
/// `100.100.100.100:53` over UDP so Android Private DNS (e.g. `dns.google`)
/// does not break Tailnet resolution.
class MagicDnsResolver {
  MagicDnsResolver({
    this.queryTimeout = const Duration(milliseconds: 1500),
    String dnsServerIp = '100.100.100.100',
    this.dnsPort = 53,
  }) : dnsServer = InternetAddress(dnsServerIp);

  static final MagicDnsResolver shared = MagicDnsResolver();

  final Duration queryTimeout;
  final InternetAddress dnsServer;
  final int dnsPort;
  final _random = Random();
  final _cache = <String, _CachedDnsEntry>{};

  static bool isTailscaleHostname(String host) {
    var clean = host.trim().toLowerCase();
    while (clean.endsWith('.')) {
      clean = clean.substring(0, clean.length - 1);
    }
    return clean.endsWith('.ts.net');
  }

  /// Resolves [hostname] via MagicDNS (`100.100.100.100:53`), falling back to
  /// system `InternetAddress.lookup` if MagicDNS is unreachable.
  Future<InternetAddress?> resolve(String hostname) async {
    var key = hostname.trim().toLowerCase();
    while (key.endsWith('.')) {
      key = key.substring(0, key.length - 1);
    }
    if (key.isEmpty) return null;

    // Already an IP literal?
    final literal = InternetAddress.tryParse(key);
    if (literal != null) return literal;

    final now = DateTime.now();
    final cached = _cache[key];
    if (cached != null && now.isBefore(cached.expiresAt)) {
      return cached.address;
    }

    final sw = Stopwatch()..start();
    var records = await _queryUdp(key, MagicDnsCodec.typeA);
    if (records.isEmpty) {
      records = await _queryUdp(key, MagicDnsCodec.typeAaaa);
    }
    sw.stop();

    if (records.isNotEmpty) {
      final first = records.first;
      final parsed = InternetAddress.tryParse(first.address);
      if (parsed != null) {
        final ttlSec = first.ttlSeconds.clamp(15, 300);
        _cache[key] = _CachedDnsEntry(
          address: parsed,
          expiresAt: now.add(Duration(seconds: ttlSec)),
        );
        debugPrint(
          '[TailRemote] [dns] MagicDNS $key -> ${parsed.address} (${sw.elapsedMilliseconds}ms, ttl=${ttlSec}s)',
        );
        return parsed;
      }
    }

    // Fallback to OS DNS if MagicDNS didn't answer.
    try {
      final lookedUp = await InternetAddress.lookup(key).timeout(queryTimeout);
      if (lookedUp.isNotEmpty) {
        final addr = lookedUp.first;
        debugPrint(
          '[TailRemote] [dns] System DNS fallback $key -> ${addr.address}',
        );
        return addr;
      }
    } catch (e) {
      debugPrint('[TailRemote] [dns] Lookup failed for $key: $e');
    }
    return null;
  }

  Future<List<MagicDnsRecord>> _queryUdp(String hostname, int qtype) async {
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      final txId = _random.nextInt(0xffff);
      final query = MagicDnsCodec.buildQuery(
        hostname,
        txId: txId,
        qtype: qtype,
      );

      final completer = Completer<List<MagicDnsRecord>>();
      late StreamSubscription<RawSocketEvent> sub;
      sub = socket.listen(
        (event) {
          if (event != RawSocketEvent.read) return;
          final datagram = socket?.receive();
          if (datagram == null) return;
          final parsed = MagicDnsCodec.parseResponse(
            datagram.data,
            expectedTxId: txId,
          );
          if (!completer.isCompleted) {
            completer.complete(parsed);
          }
          sub.cancel();
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(const []);
        },
      );

      socket.send(query, dnsServer, dnsPort);

      return await completer.future.timeout(
        queryTimeout,
        onTimeout: () => const [],
      );
    } catch (e) {
      debugPrint('[TailRemote] [dns] MagicDNS UDP error for $hostname: $e');
      return const [];
    } finally {
      socket?.close();
    }
  }
}

/// Creates a `dart:io`-backed [http.Client] that resolves `*.ts.net` hosts
/// through Tailscale MagicDNS (`100.100.100.100:53`) while preserving TLS SNI
/// and Let's Encrypt certificate verification against the original `.ts.net` host.
http.Client createMagicDnsHttpClient({MagicDnsResolver? resolver}) {
  final dns = resolver ?? MagicDnsResolver.shared;
  final ioClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8);

  ioClient.connectionFactory =
      (Uri uri, String? proxyHost, int? proxyPort) async {
    final host = uri.host;
    final port = uri.port;

    Object targetHost = proxyHost ?? host;
    final targetPort = proxyPort ?? port;

    if (proxyHost == null && MagicDnsResolver.isTailscaleHostname(host)) {
      final resolved = await dns.resolve(host);
      if (resolved != null) {
        targetHost = resolved;
      }
    }

    final rawTask = await Socket.startConnect(targetHost, targetPort);
    if (uri.scheme == 'https' && proxyHost == null) {
      // Preserve TLS SNI and Let's Encrypt cert verification against the original hostname.
      return ConnectionTask.fromSocket(
        rawTask.socket.then((raw) => SecureSocket.secure(raw, host: host)),
        rawTask.cancel,
      );
    }
    return rawTask;
  };

  return IOClient(ioClient);
}
