import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/startup/macos_login_startup.dart';
import 'package:git_workspace/features/settings/login_startup_setting.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('macOS sign-in startup changes only after an explicit click', (
    tester,
  ) async {
    const channel = MethodChannel('net.devcom.gitWorkspace/loginStartup');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    var status = 'disabled';
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'status' => status,
        'change' =>
          status = call.arguments == true ? 'approvalRequired' : 'disabled',
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LoginStartupSetting(service: MacLoginStartup())),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method), ['status']);
    final toggle = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(calls.last.arguments, isTrue);
    expect(find.textContaining('Approve Git Workspace'), findsOneWidget);
    await tester.tap(find.text('Open login settings'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'approvalSettings');

    status = 'enabled';
    await tester.tap(find.text('Check sign-in status'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(calls.last.arguments, isFalse);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
  });
}
