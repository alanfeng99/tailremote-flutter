import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tailremote_flutter/main.dart';
import 'package:tailremote_flutter/widgets/viewer_toolbar.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('HostsScreen shows empty state, Discovery sheet, and Interactive Demo', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const TailRemoteApp());
    await tester.pumpAndSettle();

    expect(find.text('TailRemote'), findsOneWidget);
    expect(find.text('Quick Connect'), findsOneWidget);
    expect(find.text('No TailRemote hosts yet'), findsOneWidget);

    // Open Discovery Settings sheet
    await tester.tap(find.text('Discovery'));
    await tester.pumpAndSettle();
    expect(find.text('Tailscale Peer Discovery'), findsOneWidget);
    expect(find.text('Seed Host Discovery (Zero-Key)'), findsOneWidget);
    expect(find.text('Tailscale Cloud REST API (Optional)'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // Connect to the built-in interactive Demo Host
    await tester.scrollUntilVisible(
      find.text('Try Demo'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Interactive Demo Host'), findsOneWidget);
    await tester.tap(find.text('Try Demo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    // Viewer toolbar and demo desktop preview should be visible
    expect(find.text('Interactive TailRemote Session Preview'), findsOneWidget);
    expect(find.text('Studio Display'), findsOneWidget);
    final toolbarMaxxing = find.descendant(
      of: find.byType(ViewerToolbar),
      matching: find.text('Maxxing · 60fps'),
    );
    expect(toolbarMaxxing, findsOneWidget);

    // Open Stream & Diagnostics sheet and toggle Stats HUD + Data Saver
    await tester.ensureVisible(toolbarMaxxing);
    await tester.pumpAndSettle();
    await tester.tap(toolbarMaxxing);
    await tester.pumpAndSettle();

    expect(find.text('Stream & Diagnostics'), findsOneWidget);
    await tester.tap(find.text('Data Saver'));
    await tester.pump();
    await tester.tap(find.text('Stats HUD'));
    await tester.pump();

    // Close sheet and confirm toolbar reflects Data Saver mode
    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(ViewerToolbar),
        matching: find.text('Data Saver'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Add Host sheet creates and lists a new host profile', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const TailRemoteApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Host'));
    await tester.pumpAndSettle();

    expect(find.text('Add TailRemote Host'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Display name'),
      'Mini Server',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tailscale MagicDNS host'),
      'mini.tailnet.ts.net',
    );

    await tester.tap(find.text('Save Host'));
    await tester.pumpAndSettle();

    expect(find.text('Mini Server'), findsOneWidget);
    expect(find.text('mini.tailnet.ts.net:7443'), findsOneWidget);
  });
}
