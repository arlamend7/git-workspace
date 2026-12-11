import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/settings/app_settings.dart';
import 'package:git_workspace/domains/settings/settings_service.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/features/settings/settings_page.dart';
import 'package:git_workspace/data/integrations/desktop_repository_launcher.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_launcher.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'launcher rejects paths that are not absolute checkout directories',
    () async {
      await expectLater(
        launchRepository('relative', RepositoryTarget.folder),
        throwsA(isA<GitFailure>()),
      );
    },
  );

  testWidgets('integration choice is saved and used to open a folder', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    addTearDown(store.dispose);
    final settings = SettingsService(store);
    await settings.write(AppSettings.editorApp, 'removed');
    final launches = <(String, RepositoryTarget, String?)>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            store: store,
            chooseDirectory: () async => '/projects/with spaces',
            installedRepositoryApps: (target) async => [
              if (target == RepositoryTarget.editor)
                (id: 'vscode', label: 'Visual Studio Code'),
            ],
            launchRepository: (path, target) async => launches.add((
              path,
              target,
              settings.read(AppSettings.editorApp),
            )),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Integrations'));
    await tester.pumpAndSettle();
    final dropdown = find.byType(DropdownButtonFormField<String>).last;
    await tester.ensureVisible(dropdown);
    expect(find.text('Previously selected app unavailable'), findsOneWidget);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visual Studio Code').last);
    await tester.pumpAndSettle();
    expect(settings.read(AppSettings.editorApp), 'vscode');
    final open = find.widgetWithText(OutlinedButton, 'Open editor');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(launches, [
      ('/projects/with spaces', RepositoryTarget.editor, 'vscode'),
    ]);
  });

  testWidgets('launch actions forward the complete repository path', (
    tester,
  ) async {
    const checkout = Checkout(
      path: '/projects/with spaces',
      name: 'Example',
      branch: 'main',
      changedFiles: 0,
    );
    final calls = <(String, RepositoryTarget)>[];
    await tester.pumpWidget(
      WorkspaceApp(
        discovery: const MemoryDiscovery([checkout]),
        launchRepository: (path, target) async => calls.add((path, target)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show actions for Example'));
    await tester.pumpAndSettle();
    for (final label in ['Open folder', 'Open terminal', 'Open editor']) {
      final action = find.text(label);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
    }
    expect(calls, [
      (checkout.path, RepositoryTarget.folder),
      (checkout.path, RepositoryTarget.terminal),
      (checkout.path, RepositoryTarget.editor),
    ]);
  });
}
