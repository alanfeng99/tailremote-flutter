import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tailremote_flutter/services/magic_dns_codec.dart';

void main() {
  group('MagicDnsCodec RFC 1035 query & response', () {
    test('builds valid A-record DNS query for *.ts.net hostname', () {
      final query = MagicDnsCodec.buildQuery(
        'alanmacbook-pro.tail629bd9.ts.net.',
        txId: 0x1234,
        qtype: MagicDnsCodec.typeA,
      );
      final view = ByteData.sublistView(query);

      expect(view.getUint16(0, Endian.big), 0x1234); // txId
      expect(view.getUint16(2, Endian.big), 0x0100); // RD=1
      expect(view.getUint16(4, Endian.big), 1); // QDCOUNT=1
      expect(view.getUint16(6, Endian.big), 0); // ANCOUNT=0

      // First label length = 'alanmacbook-pro'.length (15)
      expect(query[12], 15);
      // Tail QTYPE=1 (A), QCLASS=1 (IN)
      expect(view.getUint16(query.length - 4, Endian.big), MagicDnsCodec.typeA);
      expect(view.getUint16(query.length - 2, Endian.big), MagicDnsCodec.classIn);
    });

    test('parses A-record response with RFC 1035 0xC0 name compression pointer', () {
      // Build query for alanmacbook-pro.tail629bd9.ts.net
      final query = MagicDnsCodec.buildQuery(
        'alanmacbook-pro.tail629bd9.ts.net',
        txId: 0xBEEF,
      );
      final questionSection = query.sublist(12);

      final builder = BytesBuilder();
      // Header: txId=0xBEEF, flags=0x8180 (QR=1, RD=1, RA=1, RCODE=0), QD=1, AN=1
      builder.add([
        0xBE, 0xEF,
        0x81, 0x80,
        0x00, 0x01,
        0x00, 0x01,
        0x00, 0x00,
        0x00, 0x00,
      ]);
      builder.add(questionSection);
      // Answer: compression pointer 0xC0 0x0C -> offset 12, TYPE=A (1), CLASS=IN (1), TTL=60, RDLEN=4, 100.125.8.36
      builder.add([
        0xC0, 0x0C,
        0x00, 0x01,
        0x00, 0x01,
        0x00, 0x00, 0x00, 0x3C,
        0x00, 0x04,
        100, 125, 8, 36,
      ]);

      final records = MagicDnsCodec.parseResponse(
        builder.toBytes(),
        expectedTxId: 0xBEEF,
      );
      expect(records, hasLength(1));
      expect(records.first.address, '100.125.8.36');
      expect(records.first.isIpv6, isFalse);
      expect(records.first.ttlSeconds, 60);
    });

    test('parses AAAA record and skips CNAME records cleanly', () {
      final query = MagicDnsCodec.buildQuery(
        'host.tail629bd9.ts.net',
        txId: 0x0042,
        qtype: MagicDnsCodec.typeAaaa,
      );
      final questionSection = query.sublist(12);

      final builder = BytesBuilder();
      builder.add([
        0x00, 0x42,
        0x81, 0x80,
        0x00, 0x01,
        0x00, 0x02, // 2 answers: CNAME + AAAA
        0x00, 0x00,
        0x00, 0x00,
      ]);
      builder.add(questionSection);
      // Answer 1: CNAME (type 5) with 2-byte compressed target
      builder.add([
        0xC0, 0x0C,
        0x00, 0x05,
        0x00, 0x01,
        0x00, 0x00, 0x00, 0x1E,
        0x00, 0x02,
        0xC0, 0x0C,
      ]);
      // Answer 2: AAAA (type 28) fd7a:115c:a1e0::1
      builder.add([
        0xC0, 0x0C,
        0x00, 0x1C,
        0x00, 0x01,
        0x00, 0x00, 0x00, 0x78,
        0x00, 0x10,
        0xfd, 0x7a, 0x11, 0x5c, 0xa1, 0xe0, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01,
      ]);

      final records = MagicDnsCodec.parseResponse(
        builder.toBytes(),
        expectedTxId: 0x0042,
      );
      expect(records, hasLength(1));
      expect(records.first.isIpv6, isTrue);
      expect(records.first.address, 'fd7a:115c:a1e0:0:0:0:0:1');
      expect(records.first.ttlSeconds, 120);
    });

    test('rejects NXDOMAIN, mismatched txId, and truncated packets safely', () {
      // NXDOMAIN (RCODE=3)
      final nx = Uint8List.fromList([
        0x11, 0x22, 0x81, 0x83, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      ]);
      expect(MagicDnsCodec.parseResponse(nx, expectedTxId: 0x1122), isEmpty);

      // Mismatched txId
      expect(MagicDnsCodec.parseResponse(nx, expectedTxId: 0x9999), isEmpty);

      // Truncated packet
      expect(MagicDnsCodec.parseResponse(Uint8List.fromList([0x01, 0x02])), isEmpty);
    });
  });
}
