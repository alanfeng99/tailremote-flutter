# TailRemote Flutter

A cross-platform Flutter viewer client for [**TailRemote**](https://github.com/lewisorton/tailremote) remote desktop hosts (macOS, Windows, and Linux Wayland) over Tailscale HTTPS (`7443`) and Direct LAN / VPN (`7444`).

## Feature Parity with `lewisorton/tailremote`

| Feature | Status | Details |
| :--- | :---: | :--- |
| **Tailscale (`7443`) & Direct LAN/VPN (`7444`) hosts** | Implemented | Persisted host profiles (`shared_preferences`), Quick Connect URL parser, OS badges, Wake-on-LAN metadata |
| **Tailscale Peer Auto-Discovery (Seed Host & Cloud API)** | Implemented | Zero-key Seed Host discovery via `GET /api/peers` + `/api/device` probing, plus optional Tailscale Cloud REST API (`GET /api/v2/tailnet/{tailnet}/devices`) with local-only read-only API key |
| **TailHTTP Signaling & Control API** | Implemented | Full `TailRemoteApiClient` covering `/api/status`, `/api/auth-info`, `/api/auth`, `/api/pair-request`, `/api/pair-result`, `/api/unlock`, `/api/offer`, `/api/sessions/:id/*`, `/api/displays/*`, `/api/clipboard`, `/api/files/upload`, `/api/files/download`, and `/api/update/install` |
| **Direct Mode Auth & One-Tap Approval** | Implemented | 6-character code entry in parallel with `/api/pair-request` + `/api/pair-result` polling and session cookie persistence |
| **Remote Lock Screen Unlock** | Implemented | Detects `sessionLocked` and submits `/api/unlock` |
| **Binary SCTP DataChannel Wire Protocol (`0x01..0x16`)** | Implemented | Exact little-endian `WireCodec` matching `shared/wire_frames.h` & `web/input-sender.js` (mouse move/buttons, wheel, keyboard, UTF-8 text, magnify, cursor shape/embedded, clipboard text/files, SAS result, host update) |
| **Display Management & Virtual Displays** | Implemented | Multi-display switching, 1× / 2× HiDPI Retina toggle, Match my screen, create & remove virtual displays |
| **Stream Modes & Live Telemetry** | Implemented | `Maxxing` vs `Data Saver` (30 fps), live Stats HUD pill (FPS, RTT, bitrate, codec, Direct/DERP path), Swap Ctrl/Cmd, Windows `Ctrl+Alt+Del` (SAS) |
| **Bidirectional Clipboard & File Transfer Queue** | Implemented | Pull/push remote clipboard text, destination picker (**Downloads**, **Desktop**, **Clipboard**), streaming upload progress queue |
| **Desktop & Touch Controls** | Implemented | Pinnable floating toolbar, `InteractiveViewer` zoom/pan, pointer/scroll/keyboard capture, optional floating touch mouse dock & OS-aware special keys bar (`⌘ ⌃ ⌥ ⇧` / `Win Ctrl Alt Shift`) |
| **Interactive Demo Host** | Implemented | Built-in **Studio Mac (Demo)** profile lets you explore the entire viewer experience immediately without a live host |
| **Native WebRTC Media Decode (`flutter_webrtc`)** | Adapter Ready | Clean `RtcTransport` interface + `WebRtcTransportAdapter` stub ready to wire to `flutter_webrtc` (see [Enabling Live Native WebRTC](#enabling-live-native-webrtc)) |

## Architecture

```text
lib/
├── main.dart                     # App entry point & light/dark theme wiring
├── theme/
│   └── app_theme.dart            # Obsidian dark & crisp light design system
├── models/
│   ├── host_profile.dart         # Saved host profile (Tailscale / Direct LAN / WoL)
│   ├── host_status.dart          # /api/status, DisplayInfo, HostUpdateInfo
│   ├── session_stats.dart        # Live WebRTC & TailVision telemetry + path formatter
│   ├── stream_prefs.dart         # Maxxing/Data Saver, audio, HUD, touch & modifier prefs
│   ├── transfer_item.dart        # File upload/download queue item
│   └── wire_message.dart         # Binary opcodes 0x01..0x16 & decoded control messages
├── services/
│   ├── wire_codec.dart           # Little-endian binary encoder/decoder (shared/wire_frames.h)
│   ├── tailremote_api.dart       # TailHTTP REST/signaling client with cookie handling
│   ├── rtc_transport.dart        # Pluggable RtcTransport + DemoRtcTransport + WebRtcTransportAdapter
│   └── host_storage.dart         # Saved host repository
├── state/
│   ├── hosts_controller.dart     # Saved hosts, quick-connect URL parsing, theme mode
│   └── session_controller.dart   # Session state machine, input dispatch, displays, clipboard & files
├── screens/
│   ├── hosts_screen.dart         # Home screen with Quick Connect & Saved Hosts grid
│   └── viewer_screen.dart        # Remote desktop viewport, toolbar, HUD, sheets & overlays
└── widgets/
    ├── add_host_sheet.dart       # Add Tailscale / Direct LAN host modal
    ├── connection_overlay.dart   # Connecting, 6-char auth + approval, unlock & error card
    ├── demo_desktop_canvas.dart  # Interactive remote desktop preview & cursor tracking
    ├── display_panel_sheet.dart  # Displays, Retina 1×/2×, Match my screen, Virtual Display
    ├── host_card.dart            # Host profile card
    ├── stats_hud.dart            # Translucent live telemetry HUD pill
    ├── stream_panel_sheet.dart   # Maxxing / Data Saver, HUD, Swap Ctrl/Cmd, telemetry
    ├── touch_controls_overlay.dart # Floating mouse dock & OS-aware special keys bar
    ├── transfer_panel_sheet.dart # Bidirectional clipboard & file transfer queue
    └── viewer_toolbar.dart       # Pinnable floating glassmorphic top bar
```

## Getting Started

### Prerequisites

- Flutter SDK `3.50+` / Dart `3.14+`
- For live connections: a machine running the [TailRemote native host](https://github.com/lewisorton/tailremote) (macOS, Windows, or Linux Wayland)

### Run Locally

```sh
flutter pub get
flutter run -d chrome      # Web
flutter run -d macos       # macOS desktop
flutter run                # Connected iOS / Android device
```

### Verify & Test

```sh
flutter analyze
flutter test
flutter build web
```

## Enabling Live Native WebRTC (`flutter_webrtc`)

To keep the repository lightweight and buildable across all 6 Flutter platforms without CocoaPods/native WebRTC SDK friction, media transport is abstracted behind [`RtcTransport`](lib/services/rtc_transport.dart).

To decode live hardware HEVC/H.264 video and Opus audio from a TailRemote host:

1. Add `flutter_webrtc` to `pubspec.yaml`:
   ```sh
   flutter pub add flutter_webrtc
   ```
2. Replace `WebRtcTransportAdapter` in `lib/services/rtc_transport.dart` with an `RTCPeerConnection` implementation:
   - Create two SCTP DataChannels: reliable `'input'` (`binaryType = binary`) and unreliable `'mouse'` (`ordered: false, maxRetransmits: 0`).
   - Add a `recvonly` video transceiver (preferring `H265` / `H264`) and optional `recvonly` audio transceiver.
   - Pass `createOffer()` SDP to `TailRemoteApiClient.createOffer()`, apply the returned answer SDP via `setRemoteDescription()`, and forward `WireCodec` frames over the `'input'` and `'mouse'` channels.
   - Render the incoming `MediaStream` inside `RTCVideoView` in `ViewerScreen`.
3. For Direct LAN (`7444`) self-signed TLS certificates on mobile/desktop, configure pinned certificate verification via `HttpClient.badCertificateCallback` using the host's TLS fingerprint.

## License

Inspired by and protocol-compatible with [lewisorton/tailremote](https://github.com/lewisorton/tailremote).
