import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tailremote_flutter/models/stream_prefs.dart';
import 'package:tailremote_flutter/services/sdp_optimizer.dart';
import 'package:tailremote_flutter/services/tailremote_api.dart';
import 'package:tailremote_flutter/services/touch_gesture_controller.dart';

void main() {
  group('TouchGestureController (anti-accidental-selection)', () {
    test('trackpad single-finger drag moves cursor WITHOUT pressing mouse-down', () {
      final events = <String>[];
      final gestures = TouchGestureController(
        onMove: (pos, {dragging = false}) =>
            events.add('move:${pos.dx.toStringAsFixed(2)},${pos.dy.toStringAsFixed(2)}:drag=$dragging'),
        onButton: ({required down, required button, normalized}) =>
            events.add('btn:$button:${down ? "down" : "up"}'),
        onScroll: ({required dx, required dy}) => events.add('scroll:$dx,$dy'),
      );

      gestures.handleSingleDragStart(
        mode: TouchInputMode.trackpad,
        normalizedPosition: const Offset(0.2, 0.2),
      );
      gestures.handleSingleDragUpdate(
        mode: TouchInputMode.trackpad,
        deltaPixels: const Offset(100, 50),
        normalizedPosition: const Offset(0.3, 0.25),
        viewportSize: const Size(1000, 1000),
      );
      gestures.handleSingleDragEnd();

      expect(events.where((e) => e.startsWith('btn:')), isEmpty);
      expect(events, hasLength(1));
      expect(events.first, contains('drag=false'));
      expect(gestures.cursor.dx, greaterThan(0.5));
      expect(gestures.cursor.dy, greaterThan(0.5));
    });

    test('single tap sends left click and two-finger tap sends right click', () {
      final events = <String>[];
      var haptics = 0;
      final gestures = TouchGestureController(
        onMove: (pos, {dragging = false}) => events.add('move'),
        onButton: ({required down, required button, normalized}) =>
            events.add('btn:$button:${down ? "down" : "up"}'),
        onScroll: ({required dx, required dy}) => events.add('scroll'),
        onHaptic: () => haptics++,
      );

      gestures.handleSingleTap(
        mode: TouchInputMode.trackpad,
        normalizedPosition: const Offset(0.4, 0.4),
      );
      expect(events, ['btn:0:down', 'btn:0:up']);

      events.clear();
      gestures.handleTwoFingerTap(mode: TouchInputMode.trackpad);
      expect(events, ['btn:2:down', 'btn:2:up']);
      expect(haptics, 1);
    });

    test('long-press-drag engages deliberate mouse-down and releases on end', () {
      final events = <String>[];
      var haptics = 0;
      final gestures = TouchGestureController(
        onMove: (pos, {dragging = false}) => events.add('move:drag=$dragging'),
        onButton: ({required down, required button, normalized}) =>
            events.add('btn:$button:${down ? "down" : "up"}'),
        onScroll: ({required dx, required dy}) => events.add('scroll'),
        onHaptic: () => haptics++,
      );

      gestures.handleLongPressStart(
        mode: TouchInputMode.trackpad,
        normalizedPosition: const Offset(0.5, 0.5),
      );
      gestures.handleLongPressMoveUpdate(
        mode: TouchInputMode.trackpad,
        deltaPixels: const Offset(40, 0),
        normalizedPosition: const Offset(0.6, 0.5),
        viewportSize: const Size(400, 800),
      );
      gestures.handleLongPressEnd();

      expect(haptics, 1);
      expect(events, ['btn:0:down', 'move:drag=true', 'btn:0:up']);
    });

    test('two-finger scroll sends scroll deltas without mouse buttons', () {
      final scrolls = <Offset>[];
      final buttons = <String>[];
      final gestures = TouchGestureController(
        onMove: (pos, {dragging = false}) {},
        onButton: ({required down, required button, normalized}) =>
            buttons.add('$button:$down'),
        onScroll: ({required dx, required dy}) => scrolls.add(Offset(dx, dy)),
      );

      gestures.handleTwoFingerScroll(const Offset(0, 20));
      expect(buttons, isEmpty);
      expect(scrolls, hasLength(1));
      expect(scrolls.first.dy, lessThan(0));
    });
  });

  group('SdpOptimizer & Offer Payload', () {
    test('upgrades H.264 profile-level-id from 3.1 (1f) to 5.2 (34) for full resolution', () {
      const sampleSdp =
          'v=0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\na=rtpmap:96 H264/90000\r\na=fmtp:96 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f\r\n';
      final analysis = SdpOptimizer.optimizeOffer(sampleSdp);

      expect(analysis.sdp, contains('profile-level-id=42e034'));
      expect(analysis.hasHevc, isFalse);
      expect(analysis.supportsMain10Hdr, isFalse);
      expect(analysis.hevcLevel, isNull);
    });

    test('detects HEVC Main10 and builds high-clarity offer payload', () {
      const hevcSdp =
          'v=0\r\nm=video 9 UDP/TLS/RTP/SAVPF 98\r\na=rtpmap:98 H265/90000\r\na=fmtp:98 profile-id=2;level-id=153\r\n';
      final analysis = SdpOptimizer.optimizeOffer(hevcSdp);

      expect(analysis.hasHevc, isTrue);
      expect(analysis.supportsMain10Hdr, isTrue);
      expect(analysis.hevcLevel, 153);

      final payload = TailRemoteApiClient.buildOfferPayload(
        sdp: analysis.sdp,
        displayId: 'disp-1',
        fps: 60,
        audio: true,
        dataSaver: false,
        clientId: 'client-1',
        preferredCodec: 'H265',
        hevcLevel: analysis.hevcLevel,
        maxWidth: 3840,
        maxHeight: 2160,
        hdr: true,
      );
      expect(payload['fps'], 60);
      expect(payload['maxWidth'], 3840);
      expect(payload['maxHeight'], 2160);
      expect(payload['preferredCodec'], 'H265');
      expect(payload['hevcLevel'], 153);
      expect(payload['hdr'], isTrue);
    });
  });
}
