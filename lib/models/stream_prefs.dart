enum VideoCodecPreference {
  auto('Auto', 'auto'),
  h265('HEVC (H.265)', 'H265'),
  h264('H.264', 'H264');

  const VideoCodecPreference(this.label, this.apiValue);
  final String label;
  final String apiValue;
}

enum TouchInputMode {
  mouse('Trackpad'),
  direct('Direct Touch');

  const TouchInputMode(this.label);
  final String label;
}

/// Per-session / per-display viewer preferences mirroring `web/app.js`.
class StreamPrefs {
  const StreamPrefs({
    this.dataSaver = false,
    this.audio = true,
    this.fps = 60,
    this.codec = VideoCodecPreference.auto,
    this.showHud = false,
    this.touchMode = TouchInputMode.mouse,
    this.swapCtrlCmd = false,
    this.toolbarPinned = false,
  });

  /// `false` = Maxxing (full quality / up to 120fps), `true` = Data Saver (30fps / capped bitrate).
  final bool dataSaver;
  final bool audio;
  final int fps;
  final VideoCodecPreference codec;
  final bool showHud;
  final TouchInputMode touchMode;
  final bool swapCtrlCmd;
  final bool toolbarPinned;

  String get modeLabel => dataSaver ? 'Data Saver' : 'Maxxing';

  StreamPrefs copyWith({
    bool? dataSaver,
    bool? audio,
    int? fps,
    VideoCodecPreference? codec,
    bool? showHud,
    TouchInputMode? touchMode,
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
      swapCtrlCmd: swapCtrlCmd ?? this.swapCtrlCmd,
      toolbarPinned: toolbarPinned ?? this.toolbarPinned,
    );
  }
}
