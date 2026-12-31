import 'host_status.dart';

/// Binary DataChannel opcodes matching `shared/wire_frames.h` in lewisorton/tailremote.
class WireOp {
  WireOp._();

  // Client -> Host input frames
  static const int mouseMove = 0x01;
  static const int mouseDown = 0x02;
  static const int mouseUp = 0x03;
  static const int wheel = 0x04;
  static const int keyDown = 0x05;
  static const int keyUp = 0x06;
  static const int text = 0x07;
  static const int magnify = 0x08;
  static const int pen = 0x09;

  // Host -> Client control frames
  static const int cursorEmbedded = 0x10;
  static const int cursorShape = 0x11;
  static const int clipboardText = 0x12;
  static const int clipboardFile = 0x13;
  static const int sasResult = 0x14;
  static const int clipboardRich = 0x15;
  static const int hostUpdate = 0x16;
}

/// Modifier bitmask used in TailRemote input frames.
class KeyModifiers {
  KeyModifiers._();

  static const int shift = 1 << 0;
  static const int control = 1 << 1;
  static const int alt = 1 << 2;
  static const int meta = 1 << 3;
}

class ClipboardFileEntry {
  const ClipboardFileEntry({
    required this.name,
    required this.token,
    required this.size,
  });

  final String name;
  final String token;
  final int size;
}

/// Decoded Host -> Client binary control message (`0x10..0x16`).
sealed class HostControlMessage {
  const HostControlMessage();
}

class CursorEmbeddedMessage extends HostControlMessage {
  const CursorEmbeddedMessage({required this.embedded});
  final bool embedded;
}

class CursorShapeMessage extends HostControlMessage {
  const CursorShapeMessage({required this.cursor});
  final String cursor;
}

class ClipboardTextMessage extends HostControlMessage {
  const ClipboardTextMessage({this.text, this.fetch = false});
  final String? text;
  final bool fetch;
}

class ClipboardFileMessage extends HostControlMessage {
  const ClipboardFileMessage({required this.files});
  final List<ClipboardFileEntry> files;
}

class SasResultMessage extends HostControlMessage {
  const SasResultMessage({required this.ok});
  final bool ok;
}

class ClipboardRichMessage extends HostControlMessage {
  const ClipboardRichMessage({this.isImage = false});
  final bool isImage;
}

class HostUpdateMessage extends HostControlMessage {
  const HostUpdateMessage({required this.update});
  final HostUpdateInfo update;
}
