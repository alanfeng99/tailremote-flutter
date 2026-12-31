import 'dart:convert';
import 'dart:typed_data';

import '../models/host_status.dart';
import '../models/wire_message.dart';

/// Binary encoder/decoder for TailRemote's SCTP DataChannel protocol (`0x01..0x16`).
///
/// Exact byte layout matches `shared/wire_frames.h` and `web/input-sender.js`
/// from `lewisorton/tailremote` using little-endian encoding.
class WireCodec {
  WireCodec._();

  static const List<String> _hostUpdateStates = [
    'idle',
    'checking',
    'available',
    'downloading',
    'verifying',
    'installing',
    'error',
  ];

  static int toU16Coord(double normalized) {
    final clamped = normalized.clamp(0.0, 1.0);
    return (clamped * 65535).round();
  }

  /// `0x01` Mouse move (10 bytes): `[op:1][mods:1][x:u16le][y:u16le][seq:u32le]`
  static Uint8List encodeMouseMove({
    required double x,
    required double y,
    int modifiers = 0,
    int seq = 1,
  }) {
    final data = ByteData(10);
    data.setUint8(0, WireOp.mouseMove);
    data.setUint8(1, modifiers & 0xff);
    data.setUint16(2, toU16Coord(x), Endian.little);
    data.setUint16(4, toU16Coord(y), Endian.little);
    data.setUint32(6, seq & 0xffffffff, Endian.little);
    return data.buffer.asUint8List();
  }

  /// `0x02` / `0x03` Mouse button (11 bytes):
  /// `[op:1][mods:1][button:1][x:u16le][y:u16le][seq:u32le]`
  static Uint8List encodeMouseButton({
    required bool down,
    required int button,
    required double x,
    required double y,
    int modifiers = 0,
    int seq = 1,
  }) {
    final data = ByteData(11);
    data.setUint8(0, down ? WireOp.mouseDown : WireOp.mouseUp);
    data.setUint8(1, modifiers & 0xff);
    data.setUint8(2, button & 0xff);
    data.setUint16(3, toU16Coord(x), Endian.little);
    data.setUint16(5, toU16Coord(y), Endian.little);
    data.setUint32(7, seq & 0xffffffff, Endian.little);
    return data.buffer.asUint8List();
  }

  /// `0x04` Wheel (15 bytes):
  /// `[op:1][mods:1][flags:1][x:u16le][y:u16le][dx:f32le][dy:f32le]`
  static Uint8List encodeWheel({
    required double dx,
    required double dy,
    double? x,
    double? y,
    bool pixel = true,
    int modifiers = 0,
  }) {
    final hasCoords = x != null && y != null && x.isFinite && y.isFinite;
    final flags = (pixel ? 1 : 0) | (hasCoords ? 2 : 0);
    final data = ByteData(15);
    data.setUint8(0, WireOp.wheel);
    data.setUint8(1, modifiers & 0xff);
    data.setUint8(2, flags);
    data.setUint16(3, hasCoords ? toU16Coord(x) : 0, Endian.little);
    data.setUint16(5, hasCoords ? toU16Coord(y) : 0, Endian.little);
    data.setFloat32(7, dx, Endian.little);
    data.setFloat32(11, dy, Endian.little);
    return data.buffer.asUint8List();
  }

  /// `0x05` / `0x06` Key event (`4 + len` bytes):
  /// `[op:1][mods:1][repeat:1][len:1][code_utf8:len]`
  static Uint8List encodeKey({
    required bool down,
    required String code,
    int modifiers = 0,
    bool repeat = false,
  }) {
    final encoded = utf8.encode(code);
    if (encoded.isEmpty || encoded.length > 255) {
      throw ArgumentError.value(code, 'code', 'Key code must be 1..255 UTF-8 bytes');
    }
    final bytes = Uint8List(4 + encoded.length);
    bytes[0] = down ? WireOp.keyDown : WireOp.keyUp;
    bytes[1] = modifiers & 0xff;
    bytes[2] = repeat ? 1 : 0;
    bytes[3] = encoded.length;
    bytes.setRange(4, 4 + encoded.length, encoded);
    return bytes;
  }

  /// `0x07` UTF-8 text (`3 + len` bytes):
  /// `[op:1][len:u16le][utf8:len]`
  static Uint8List encodeText(String text) {
    final encoded = utf8.encode(text);
    if (encoded.isEmpty || encoded.length > 0xffff) {
      throw ArgumentError.value(text, 'text', 'Text must be 1..65535 UTF-8 bytes');
    }
    final bytes = Uint8List(3 + encoded.length);
    final view = ByteData.sublistView(bytes);
    view.setUint8(0, WireOp.text);
    view.setUint16(1, encoded.length, Endian.little);
    bytes.setRange(3, 3 + encoded.length, encoded);
    return bytes;
  }

  /// `0x08` Magnify / pinch gesture (11 bytes):
  /// `[op:1][phase:1][hasPos:1][x:u16le][y:u16le][amount:f32le]`
  static Uint8List encodeMagnify({
    required int phase,
    required double amount,
    double? x,
    double? y,
  }) {
    final hasPos = x != null && y != null && x.isFinite && y.isFinite;
    final data = ByteData(11);
    data.setUint8(0, WireOp.magnify);
    data.setUint8(1, phase & 0xff);
    data.setUint8(2, hasPos ? 1 : 0);
    data.setUint16(3, hasPos ? toU16Coord(x) : 0, Endian.little);
    data.setUint16(5, hasPos ? toU16Coord(y) : 0, Endian.little);
    data.setFloat32(7, amount, Endian.little);
    return data.buffer.asUint8List();
  }

  /// Decodes a binary Host -> Client control message (`0x10..0x16`).
  static HostControlMessage? decodeHostMessage(Uint8List bytes) {
    final len = bytes.length;
    if (len < 1) return null;
    final view = ByteData.sublistView(bytes);
    final op = bytes[0];

    switch (op) {
      case WireOp.cursorEmbedded:
        if (len < 2) return null;
        return CursorEmbeddedMessage(embedded: bytes[1] != 0);

      case WireOp.cursorShape:
        if (len < 2) return null;
        final slen = bytes[1];
        if (len < 2 + slen) return null;
        return CursorShapeMessage(
          cursor: utf8.decode(bytes.sublist(2, 2 + slen), allowMalformed: true),
        );

      case WireOp.clipboardText:
        if (len < 6) return null;
        final flags = bytes[1];
        final tlen = view.getUint32(2, Endian.little);
        if ((flags & 1) != 0) {
          return const ClipboardTextMessage(fetch: true);
        }
        if (len < 6 + tlen) return null;
        return ClipboardTextMessage(
          text: utf8.decode(bytes.sublist(6, 6 + tlen), allowMalformed: true),
        );

      case WireOp.clipboardFile:
        if (len < 3) return null;
        final count = view.getUint16(1, Endian.little).clamp(0, 32);
        var off = 3;
        final files = <ClipboardFileEntry>[];
        for (var i = 0; i < count; i++) {
          if (off + 12 > len) return null;
          final sizeLo = view.getUint32(off, Endian.little);
          final sizeHi = view.getUint32(off + 4, Endian.little);
          final size = sizeHi * 0x100000000 + sizeLo;
          off += 8;
          final tokenLen = view.getUint16(off, Endian.little);
          off += 2;
          if (off + tokenLen + 2 > len) return null;
          final token = utf8.decode(bytes.sublist(off, off + tokenLen), allowMalformed: true);
          off += tokenLen;
          final nameLen = view.getUint16(off, Endian.little);
          off += 2;
          if (off + nameLen > len) return null;
          final name = utf8.decode(bytes.sublist(off, off + nameLen), allowMalformed: true);
          off += nameLen;
          files.add(ClipboardFileEntry(name: name, token: token, size: size));
        }
        return files.isEmpty ? null : ClipboardFileMessage(files: files);

      case WireOp.sasResult:
        if (len < 2) return null;
        return SasResultMessage(ok: bytes[1] != 0);

      case WireOp.clipboardRich:
        return ClipboardRichMessage(isImage: len >= 2 && (bytes[1] & 1) != 0);

      case WireOp.hostUpdate:
        if (len < 9) return null;
        final stateIdx = bytes[1];
        if (stateIdx >= _hostUpdateStates.length) return null;
        final state = _hostUpdateStates[stateIdx];
        final progressPct = bytes[2];
        if (progressPct > 100 && progressPct != 255) return null;
        var off = 3;
        final availLen = view.getUint16(off, Endian.little);
        off += 2;
        if (off + availLen + 2 > len) return null;
        final available = utf8.decode(bytes.sublist(off, off + availLen), allowMalformed: true);
        off += availLen;
        final errLen = view.getUint16(off, Endian.little);
        off += 2;
        if (off + errLen + 2 > len) return null;
        final error = utf8.decode(bytes.sublist(off, off + errLen), allowMalformed: true);
        off += errLen;
        final notesLen = view.getUint16(off, Endian.little);
        off += 2;
        if (off + notesLen > len) return null;
        final notes = utf8.decode(bytes.sublist(off, off + notesLen), allowMalformed: true);
        return HostUpdateMessage(
          update: HostUpdateInfo(
            state: state,
            progress: progressPct <= 100 ? progressPct / 100.0 : null,
            available: available.isNotEmpty ? available : null,
            error: error.isNotEmpty ? error : null,
            notes: notes.isNotEmpty ? notes : null,
          ),
        );

      default:
        return null;
    }
  }
}
