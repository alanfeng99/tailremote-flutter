enum VideoCodecPreference {
  auto('Auto', 'auto'),
  h265('HEVC (H.265)', 'H265'),
  h264('H.264', 'H264');

  const VideoCodecPreference(this.label, this.apiValue);
  final String label;
  final String apiValue;
}

enum TouchInputMode {
  trackpad('Trackpad'),
  direct('Direct');

  const TouchInputMode(this.label);
  final String label;
}

enum CursorSize {
  normal('Normal', 1.0),
  large('Large', 1.35),
  extraLarge('XL', 1.75);

  const CursorSize(this.label, this.scale);
  final String label;
  final double scale;
}

/// Per-session / per-display viewer preferences mirroring `web/app.js`.
class StreamPrefs {
  const StreamPrefs({
    this.dataSaver = false,
    this.audio = true,
    this.fps = 60,
    this.codec = VideoCodecPreference.h264,
    this.showHud = false,
    this.touchMode = TouchInputMode.trackpad,
    this.cursorSize = CursorSize.large,
    this.magnifierEnabled = true,
    this.swapCtrlCmd = false,
    this.toolbarPinned = false,
  });

  /// `false` = Maxxing (full clarity, up to 3840x2160), `true` = Data Saver (30fps / 1080p).
  final bool dataSaver;
  final bool audio;

  /// Target frame rate (`30`, `60`, or `120`). Defaults to `60` for optimal sharpness on mobile.
  final int fps;
  final VideoCodecPreference codec;
  final bool showHud;
  final TouchInputMode touchMode;
  final CursorSize cursorSize;
  final bool magnifierEnabled;
  final bool swapCtrlCmd;
  final bool toolbarPinned;

  String get modeLabel => dataSaver ? 'Data Saver' : 'Maxxing · ${fps}fps';

  StreamPrefs copyWith({
    bool? dataSaver,
    bool? audio,
    int? fps,
    VideoCodecPreference? codec,
    bool? showHud,
    TouchInputMode? touchMode,
    CursorSize? cursorSize,
    bool? magnifierEnabled,
    bool? swapCtrlCmd,
    bool? toolbarPinned,
  }) {
    return StreamPrefs(
      dataSaver: dataSaver ?? this.dataSaver,
      audio: audio ?? this.audio,
      fps: fps ?? this.fps,
      codec: codec ?? this.codec,
      showHud: showHud ?? this.showHud,
      touchMode: touchMode ?? this.touchMode,
      cursorSize: cursorSize ?? this.cursorSize,
      magnifierEnabled: magnifierEnabled ?? this.magnifierEnabled,
      swapCtrlCmd: swapCtrlCmd ?? this.swapCtrlCmd,
      toolbarPinned: toolbarPinned ?? this.toolbarPinned,
    );
  }
}
