import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tailremote_flutter/models/wire_message.dart';
import 'package:tailremote_flutter/services/wire_codec.dart';

void main() {
  group('WireCodec client -> host encoding', () {
    test('encodes 0x01 mouse move frame (10 bytes little-endian)', () {
      final bytes = WireCodec.encodeMouseMove(
        x: 0.5,
        y: 1.0,
        modifiers: KeyModifiers.shift | KeyModifiers.meta,
        seq: 42,
      );
      expect(bytes.length, 10);
      final view = ByteData.sublistView(bytes);
      expect(view.getUint8(0), WireOp.mouseMove);
      expect(view.getUint8(1), KeyModifiers.shift | KeyModifiers.meta);
      expect(view.getUint16(2, Endian.little), 32768);
      expect(view.getUint16(4, Endian.little), 65535);
      expect(view.getUint32(6, Endian.little), 42);
    });

    test('encodes 0x02 / 0x03 mouse button frame (11 bytes)', () {
      final down = WireCodec.encodeMouseButton(
        down: true,
        button: 2,
        x: 0.0,
        y: 0.25,
        modifiers: KeyModifiers.control,
        seq: 7,
      );
      expect(down.length, 11);
      final view = ByteData.sublistView(down);
      expect(view.getUint8(0), WireOp.mouseDown);
      expect(view.getUint8(1), KeyModifiers.control);
      expect(view.getUint8(2), 2);
      expect(view.getUint16(3, Endian.little), 0);
      expect(view.getUint16(5, Endian.little), 16384);
      expect(view.getUint32(7, Endian.little), 7);

      final up = WireCodec.encodeMouseButton(
        down: false,
        button: 0,
        x: 1.0,
        y: 1.0,
        seq: 8,
      );
      expect(up[0], WireOp.mouseUp);
    });

    test('encodes 0x04 wheel frame (15 bytes)', () {
      final bytes = WireCodec.encodeWheel(
        dx: -12.5,
        dy: 48.0,
        x: 0.5,
        y: 0.5,
        pixel: true,
      );
      expect(bytes.length, 15);
      final view = ByteData.sublistView(bytes);
      expect(view.getUint8(0), WireOp.wheel);
      expect(view.getUint8(2), 3); // pixel (1) | hasCoords (2)
      expect(view.getFloat32(7, Endian.little), closeTo(-12.5, 0.001));
      expect(view.getFloat32(11, Endian.little), closeTo(48.0, 0.001));
    });

    test('encodes 0x05 / 0x06 key frame and 0x07 UTF-8 text frame', () {
      final key = WireCodec.encodeKey(
        down: true,
        code: 'KeyA',
        modifiers: KeyModifiers.alt,
        repeat: true,
      );
      expect(key[0], WireOp.keyDown);
      expect(key[1], KeyModifiers.alt);
      expect(key[2], 1);
      expect(key[3], 4);
      expect(utf8.decode(key.sublist(4)), 'KeyA');

      final text = WireCodec.encodeText('Hello 世界');
      final textView = ByteData.sublistView(text);
      expect(text[0], WireOp.text);
      final len = textView.getUint16(1, Endian.little);
      expect(utf8.decode(text.sublist(3, 3 + len)), 'Hello 世界');
    });
  });

  group('WireCodec host -> client decoding', () {
    test('decodes 0x10 cursor embedded and 0x11 cursor shape', () {
      final embedded = WireCodec.decodeHostMessage(Uint8List.fromList([0x10, 1]));
      expect(embedded, isA<CursorEmbeddedMessage>());
      expect((embedded as CursorEmbeddedMessage).embedded, isTrue);

      final shapeBytes = Uint8List.fromList([0x11, 7, ...utf8.encode('pointer')]);
      final shape = WireCodec.decodeHostMessage(shapeBytes);
      expect(shape, isA<CursorShapeMessage>());
      expect((shape as CursorShapeMessage).cursor, 'pointer');
    });

    test('decodes 0x12 clipboard text (inline and fetch flag)', () {
      final payload = utf8.encode('copied text');
      final inline = ByteData(6 + payload.length);
      inline.setUint8(0, WireOp.clipboardText);
      inline.setUint8(1, 0);
      inline.setUint32(2, payload.length, Endian.little);
      final raw = inline.buffer.asUint8List()..setRange(6, 6 + payload.length, payload);

      final decoded = WireCodec.decodeHostMessage(raw);
      expect(decoded, isA<ClipboardTextMessage>());
      expect((decoded as ClipboardTextMessage).text, 'copied text');
      expect(decoded.fetch, isFalse);

      final fetchOnly = Uint8List.fromList([0x12, 1, 0, 0, 0, 0]);
      final decodedFetch = WireCodec.decodeHostMessage(fetchOnly);
      expect((decodedFetch as ClipboardTextMessage).fetch, isTrue);
    });

    test('decodes 0x14 SAS result and 0x16 host update state', () {
      final sas = WireCodec.decodeHostMessage(Uint8List.fromList([0x14, 1]));
      expect((sas as SasResultMessage).ok, isTrue);

      final avail = utf8.encode('2.0.0');
      final notes = utf8.encode('Faster HEVC');
      final buf = BytesBuilder()
        ..addByte(WireOp.hostUpdate)
        ..addByte(3) // downloading
        ..addByte(45) // 45%
        ..add([avail.length, 0])
        ..add(avail)
        ..add([0, 0]) // empty error
        ..add([notes.length, 0])
        ..add(notes);

      final updateMsg = WireCodec.decodeHostMessage(buf.toBytes());
      expect(updateMsg, isA<HostUpdateMessage>());
      final update = (updateMsg as HostUpdateMessage).update;
      expect(update.state, 'downloading');
      expect(update.progress, closeTo(0.45, 0.001));
      expect(update.available, '2.0.0');
      expect(update.notes, 'Faster HEVC');
    });
  });
}
