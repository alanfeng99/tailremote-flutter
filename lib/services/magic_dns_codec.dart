import 'dart:typed_data';

/// A single DNS A or AAAA record decoded from an RFC 1035 response.
class MagicDnsRecord {
  const MagicDnsRecord({
    required this.address,
    required this.isIpv6,
    required this.ttlSeconds,
  });

  final String address;
  final bool isIpv6;
  final int ttlSeconds;

  @override
  String toString() =>
      'MagicDnsRecord($address, ipv6=$isIpv6, ttl=${ttlSeconds}s)';
}

/// Minimal zero-dependency RFC 1035 DNS wire codec for Tailscale MagicDNS
/// (`100.100.100.100:53`) A and AAAA lookups.
class MagicDnsCodec {
  MagicDnsCodec._();

  static const int typeA = 1;
  static const int typeAaaa = 28;
  static const int classIn = 1;

  /// Builds a standard recursive RFC 1035 DNS query packet.
  static Uint8List buildQuery(
    String hostname, {
    required int txId,
    int qtype = typeA,
  }) {
    var clean = hostname.trim();
    while (clean.endsWith('.')) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (clean.isEmpty) {
      throw ArgumentError.value(hostname, 'hostname', 'Hostname cannot be empty');
    }

    final labels = clean.split('.');
    final builder = BytesBuilder(copy: false);

    // 12-byte DNS header
    final header = ByteData(12);
    header.setUint16(0, txId & 0xffff, Endian.big); // ID
    header.setUint16(2, 0x0100, Endian.big); // Flags: standard query, RD=1
    header.setUint16(4, 1, Endian.big); // QDCOUNT = 1
    header.setUint16(6, 0, Endian.big); // ANCOUNT = 0
    header.setUint16(8, 0, Endian.big); // NSCOUNT = 0
    header.setUint16(10, 0, Endian.big); // ARCOUNT = 0
    builder.add(header.buffer.asUint8List());

    // QNAME
    for (final label in labels) {
      final bytes = label.codeUnits;
      if (bytes.isEmpty || bytes.length > 63) {
        throw ArgumentError.value(
          hostname,
          'hostname',
          'Invalid DNS label length in "$hostname"',
        );
      }
      builder.addByte(bytes.length);
      builder.add(bytes);
    }
    builder.addByte(0); // Root label terminator

    // QTYPE + QCLASS
    final tail = ByteData(4);
    tail.setUint16(0, qtype & 0xffff, Endian.big);
    tail.setUint16(2, classIn, Endian.big);
    builder.add(tail.buffer.asUint8List());

    return builder.toBytes();
  }

  /// Parses A and AAAA answer records from an RFC 1035 DNS response packet.
  ///
  /// Handles RFC 1035 name compression pointers (`0xC0`) safely and returns an
  /// empty list for malformed packets, mismatched transaction IDs, or non-zero RCODEs.
  static List<MagicDnsRecord> parseResponse(
    Uint8List packet, {
    int? expectedTxId,
  }) {
    if (packet.length < 12) return const [];
    final view = ByteData.sublistView(packet);

    final txId = view.getUint16(0, Endian.big);
    if (expectedTxId != null && txId != (expectedTxId & 0xffff)) {
      return const [];
    }

    final flags = view.getUint16(2, Endian.big);
    final isResponse = (flags & 0x8000) != 0;
    final rcode = flags & 0x000f;
    if (!isResponse || rcode != 0) return const [];

    final qdCount = view.getUint16(4, Endian.big);
    final anCount = view.getUint16(6, Endian.big);
    if (anCount == 0) return const [];

    var offset = 12;

    // Skip Question section
    for (var i = 0; i < qdCount; i++) {
      final next = _skipName(packet, offset);
      if (next < 0 || next + 4 > packet.length) return const [];
      offset = next + 4; // QTYPE (2) + QCLASS (2)
    }

    // Parse Answer section
    final records = <MagicDnsRecord>[];
    for (var i = 0; i < anCount; i++) {
      final next = _skipName(packet, offset);
      if (next < 0 || next + 10 > packet.length) break;
      offset = next;

      final type = view.getUint16(offset, Endian.big);
      final rclass = view.getUint16(offset + 2, Endian.big);
      final ttl = view.getUint32(offset + 4, Endian.big);
      final rdLength = view.getUint16(offset + 8, Endian.big);
      offset += 10;

      if (offset + rdLength > packet.length) break;

      if (rclass == classIn && type == typeA && rdLength == 4) {
        final ip =
            '${packet[offset]}.${packet[offset + 1]}.${packet[offset + 2]}.${packet[offset + 3]}';
        records.add(
          MagicDnsRecord(address: ip, isIpv6: false, ttlSeconds: ttl),
        );
      } else if (rclass == classIn && type == typeAaaa && rdLength == 16) {
        final groups = <String>[];
        for (var g = 0; g < 16; g += 2) {
          final part = view.getUint16(offset + g, Endian.big);
          groups.add(part.toRadixString(16));
        }
        records.add(
          MagicDnsRecord(
            address: groups.join(':'),
            isIpv6: true,
            ttlSeconds: ttl,
          ),
        );
      }

      offset += rdLength;
    }

    return records;
  }

  /// Advances past an RFC 1035 domain name (handles label sequences and 0xC0 compression pointers).
  static int _skipName(Uint8List packet, int startOffset) {
    var offset = startOffset;
    var steps = 0;
    while (offset < packet.length && steps < 128) {
      steps++;
      final len = packet[offset];
      if (len == 0) {
        return offset + 1;
      }
      if ((len & 0xc0) == 0xc0) {
        // 2-byte compression pointer terminates the inline name
        return (offset + 2 <= packet.length) ? offset + 2 : -1;
      }
      if ((len & 0xc0) != 0) {
        return -1; // Invalid reserved label bits
      }
      offset += 1 + len;
    }
    return -1;
  }
}
