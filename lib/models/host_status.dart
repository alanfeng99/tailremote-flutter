import 'host_profile.dart';

/// A physical or virtual display reported by `/api/status`.
class DisplayInfo {
  const DisplayInfo({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.pixelWidth,
    required this.pixelHeight,
    this.refreshRate = 60,
    this.primary = false,
    this.isVirtual = false,
    this.cursorBaked = false,
    this.hdr = false,
  });

  final String id;
  final String name;
  final int width;
  final int height;
  final int pixelWidth;
  final int pixelHeight;
  final double refreshRate;
  final bool primary;
  final bool isVirtual;
  final bool cursorBaked;
  final bool hdr;

  double get scaleFactor => width > 0 ? pixelWidth / width : 1.0;

  String get scaleLabel {
    final rounded = double.parse(scaleFactor.toStringAsFixed(2));
    final text = rounded == rounded.roundToDouble()
        ? rounded.toInt().toString()
        : rounded.toString();
    return '$text×';
  }

  String get metaLabel => '$width × $height · $scaleLabel · ${refreshRate.round()} Hz';

  factory DisplayInfo.fromJson(Map<String, dynamic> json) {
    final width = (json['width'] as num?)?.toInt() ?? 1920;
    final height = (json['height'] as num?)?.toInt() ?? 1080;
    return DisplayInfo(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Display').toString(),
      width: width,
      height: height,
      pixelWidth: (json['pixelWidth'] as num?)?.toInt() ?? width,
      pixelHeight: (json['pixelHeight'] as num?)?.toInt() ?? height,
      refreshRate: (json['refreshRate'] as num?)?.toDouble() ?? 60,
      primary: json['primary'] == true,
      isVirtual: json['isVirtual'] == true,
      cursorBaked: json['cursorBaked'] == true,
      hdr: json['hdr'] == true,
    );
  }

  DisplayInfo copyWith({
    String? id,
    String? name,
    int? width,
    int? height,
    int? pixelWidth,
    int? pixelHeight,
    double? refreshRate,
    bool? primary,
    bool? isVirtual,
    bool? cursorBaked,
    bool? hdr,
  }) {
    return DisplayInfo(
      id: id ?? this.id,
      name: name ?? this.name,
      width: width ?? this.width,
      height: height ?? this.height,
      pixelWidth: pixelWidth ?? this.pixelWidth,
      pixelHeight: pixelHeight ?? this.pixelHeight,
      refreshRate: refreshRate ?? this.refreshRate,
      primary: primary ?? this.primary,
      isVirtual: isVirtual ?? this.isVirtual,
      cursorBaked: cursorBaked ?? this.cursorBaked,
      hdr: hdr ?? this.hdr,
    );
  }
}

/// Host self-update state mirrored from `/api/status` and `BIN_HOST_UPDATE (0x16)`.
class HostUpdateInfo {
  const HostUpdateInfo({
    required this.state,
    this.current,
    this.available,
    this.progress,
    this.error,
    this.notes,
  });

  final String state;
  final String? current;
  final String? available;
  final double? progress;
  final String? error;
  final String? notes;

  bool get isBusy =>
      state == 'downloading' || state == 'verifying' || state == 'installing';

  bool get hasUpdate =>
      (available != null && available!.isNotEmpty) ||
      isBusy ||
      state == 'available' ||
      state == 'error';

  factory HostUpdateInfo.fromJson(Map<String, dynamic> json) {
    return HostUpdateInfo(
      state: (json['state'] ?? 'idle').toString(),
      current: json['current']?.toString(),
      available: json['available']?.toString(),
      progress: (json['progress'] as num?)?.toDouble(),
      error: json['error']?.toString(),
      notes: json['notes']?.toString(),
    );
  }
}

/// Host capabilities & status returned by `GET /api/status`.
class HostStatus {
  const HostStatus({
    required this.name,
    required this.platform,
    required this.displays,
    this.codecs = const ['H265', 'H264'],
    this.supportsQualityMode = true,
    this.virtualDisplays = true,
    this.sessionLocked = false,
    this.canUnlock = false,
    this.sameDevice = false,
    this.screenRecording = true,
    this.desktopSessionUnavailable = false,
    this.runningAsRoot = false,
    this.update,
  });

  final String name;
  final HostPlatform platform;
  final List<DisplayInfo> displays;
  final List<String> codecs;
  final bool supportsQualityMode;
  final bool virtualDisplays;
  final bool sessionLocked;
  final bool canUnlock;
  final bool sameDevice;
  final bool screenRecording;
  final bool desktopSessionUnavailable;
  final bool runningAsRoot;
  final HostUpdateInfo? update;

  factory HostStatus.fromJson(Map<String, dynamic> json) {
    final rawDisplays = (json['displays'] as List?) ?? const [];
    final rawCodecs = (json['codecs'] as List?) ?? const [];
    final rawUpdate = json['update'];
    return HostStatus(
      name: (json['name'] ?? 'TailRemote Host').toString(),
      platform: HostPlatform.fromApi(json['platform']?.toString()),
      displays: rawDisplays
          .whereType<Map<String, dynamic>>()
          .map(DisplayInfo.fromJson)
          .toList(),
      codecs: rawCodecs.map((e) => e.toString()).toList(),
      supportsQualityMode: json['supportsQualityMode'] != false,
      virtualDisplays: json['virtualDisplays'] != false,
      sessionLocked: json['sessionLocked'] == true,
      canUnlock: json['canUnlock'] == true,
      sameDevice: json['sameDevice'] == true,
      screenRecording: json['screenRecording'] != false,
      desktopSessionUnavailable: json['desktopSessionUnavailable'] == true,
      runningAsRoot: json['runningAsRoot'] == true,
      update: rawUpdate is Map<String, dynamic>
          ? HostUpdateInfo.fromJson(rawUpdate)
          : null,
    );
  }

  HostStatus copyWith({
    String? name,
    HostPlatform? platform,
    List<DisplayInfo>? displays,
    List<String>? codecs,
    bool? supportsQualityMode,
    bool? virtualDisplays,
    bool? sessionLocked,
    bool? canUnlock,
    bool? sameDevice,
    bool? screenRecording,
    bool? desktopSessionUnavailable,
    bool? runningAsRoot,
    HostUpdateInfo? update,
  }) {
    return HostStatus(
      name: name ?? this.name,
      platform: platform ?? this.platform,
      displays: displays ?? this.displays,
      codecs: codecs ?? this.codecs,
      supportsQualityMode: supportsQualityMode ?? this.supportsQualityMode,
      virtualDisplays: virtualDisplays ?? this.virtualDisplays,
      sessionLocked: sessionLocked ?? this.sessionLocked,
      canUnlock: canUnlock ?? this.canUnlock,
      sameDevice: sameDevice ?? this.sameDevice,
      screenRecording: screenRecording ?? this.screenRecording,
      desktopSessionUnavailable:
          desktopSessionUnavailable ?? this.desktopSessionUnavailable,
      runningAsRoot: runningAsRoot ?? this.runningAsRoot,
      update: update ?? this.update,
    );
  }
}
