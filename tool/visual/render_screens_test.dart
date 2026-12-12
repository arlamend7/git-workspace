// Renders real screens with the bundled fonts so they can be compared with the
// Stitch exports. Run: SHOT_DIR=/some/dir flutter test tool/visual/render_screens_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/demo/demo_repositories.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/features/setup/onboarding_page.dart';
import 'package:git_workspace/features/setup/setup_tools.dart';
import 'package:git_workspace/shared/themes/workspace_theme.dart';
import 'package:git_workspace/domains/repositories/contracts/synchronize_operations.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/discovery_scan.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:git_workspace/domains/repositories/models/remote_outcome.dart';
import 'package:git_workspace/domains/repositories/models/git_remote.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _font(String family, Future<ByteData> data) async {
  final loader = FontLoader(family)..addFont(data);
  await loader.load();
}

Future<void> _shoot(
  WidgetTester tester,
  GlobalKey key,
  String name, {
  bool settle = true,
}) async {
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory(Platform.environment['SHOT_DIR']!)
      ..createSync(recursive: true);
    File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<GlobalKey> _open(
  WidgetTester tester, {
  Size size = const Size(1100, 900),
  bool demo = false,
  Future<String?> Function()? choose,
  ScanFn? scan,
  SynchronizeOperations? sync,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final storage = MemoryWorkspaceStorage();
  await storage.write(
    jsonEncode({
      'version': 1,
      'accounts': [
        for (final (id, provider, host, user) in [
          ('a', 'GitHub', 'github.com', 'arlamend7'),
          ('b', 'GitHub', 'github.com', 'work-account'),
          ('c', 'Azure DevOps', 'dev.azure.com', 'company-account'),
        ])
          {
            'id': id,
            'provider': provider,
            'host': host,
            'label': user,
            'username': user,
            'method': 'System Git',
          },
      ],
    }),
  );
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: WorkspaceApp(
        storage: storage,
        clone: demo ? _demo.clone : null,
        branches: demo ? _demo : null,
        synchronize: sync ?? (demo ? _demo : null),
        scanCheckoutFolders: scan,
        validateCheckout: scan == null
            ? null
            : (path) async => _found(path, path.split('/').last),
        chooseDirectory: choose ?? (demo ? () async => '/demo' : null),
        discovery: demo
            ? _demo
            : const MemoryDiscovery([
                Checkout(
                  path: '~/Projects/universal_remote_app',
                  name: 'universal_remote_app',
                  branch: 'main',
                  changedFiles: 3,
                  behind: 2,
                  ahead: 0,
                  upstream: 'origin/main',
                  upstreamRemote: 'origin',
                  remotes: [
                    GitRemote('origin', 'https://github.com/arlamend7/u.git'),
                    GitRemote(
                      'upstream',
                      'https://github.com/work-account/u.git',
                    ),
                  ],
                ),
                Checkout(
                  path: '~/Projects/portfolio',
                  name: 'portfolio',
                  branch: 'main',
                  changedFiles: 0,
                ),
                Checkout(
                  path: '~/Work/company_portal',
                  name: 'company_portal',
                  branch: 'main',
                  changedFiles: 0,
                ),
              ]),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

final _demo = DemoRepositories();

typedef ScanFn = Future<DiscoveryResults> Function(
  DiscoveryScan scan, {
  required bool Function() cancelled,
  required void Function(DiscoveryProgress progress) onProgress,
});

class _FailingSync implements SynchronizeOperations {
  @override
  Future<List<RemoteOutcome>> fetch(
    Checkout checkout, {
    Set<String>? only,
  }) async => const [];

  @override
  Future<void> pull(Checkout checkout) async => throw const GitFailure(
    'Pull failed.',
    command: 'git pull --rebase origin main',
    output:
        'error: cannot pull with rebase: You have unstaged changes.\n'
        'error: please commit or stash them.',
    exitCode: 128,
  );
}

Checkout _found(String path, String name, {String branch = 'main'}) => Checkout(
  path: path,
  name: name,
  branch: branch,
  changedFiles: 0,
  remotes: const [],
);

void main() {
  setUpAll(() async {
    await _font('Geist', rootBundle.load('assets/fonts/Geist.ttf'));
    await _font(
      'Space Grotesk',
      rootBundle.load('assets/fonts/SpaceGrotesk.ttf'),
    );
    await _font(
      'Space Mono',
      rootBundle.load('assets/fonts/SpaceMono-Regular.ttf'),
    );
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    final icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      await _font(
        'MaterialIcons',
        Future.value(ByteData.sublistView(icons.readAsBytesSync())),
      );
    }
  });

  testWidgets('repositories', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final key = await _open(tester);
    await tester.tap(find.widgetWithText(Tab, 'Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show actions for universal_remote_app'));
    await _shoot(tester, key, 'repositories');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('accounts', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final key = await _open(tester);
    await tester.tap(find.widgetWithText(Tab, 'Accounts'));
    await _shoot(tester, key, 'accounts');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('settings', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final key = await _open(tester);
    await tester.tap(find.widgetWithText(Tab, 'Settings'));
    await tester.pumpAndSettle();
    await _shoot(tester, key, 'settings');
    debugDefaultTargetPlatformOverride = null;
  });

  Future<void> shootAfter(
    WidgetTester tester,
    String name,
    Future<void> Function() steps,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final key = await _open(tester, size: const Size(760, 900), demo: true);
    await tester.tap(find.widgetWithText(Tab, 'Repositories'));
    await tester.pumpAndSettle();
    await steps();
    await _shoot(tester, key, name);
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('clone', (tester) async {
    await shootAfter(tester, 'clone', () async {
      await tester.tap(find.text('Clone').first);
      await tester.pumpAndSettle();
    });
  });

  testWidgets('branches', (tester) async {
    await shootAfter(tester, 'branches', () async {
      await tester.tap(find.byTooltip('Show actions for workspace-api'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Branches'));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('create_branch', (tester) async {
    await shootAfter(tester, 'create_branch', () async {
      await tester.tap(find.byTooltip('Show actions for workspace-api'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Branches'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New branch'));
      await tester.pumpAndSettle();
    });
  });

  Future<void> discovery(
    WidgetTester tester,
    String name, {
    ScanFn? scan,
    bool scanNow = false,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final folders = ['~/Projects', '~/Work'].iterator;
    final key = await _open(
      tester,
      size: const Size(760, 900),
      demo: true,
      choose: () async => folders.moveNext() ? folders.current : null,
      scan:
          scan ??
          (scan, {required cancelled, required onProgress}) async =>
              (checkouts: <Checkout>[], skipped: 0),
    );
    await tester.tap(find.widgetWithText(Tab, 'Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discover repositories'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Choose folder to scan'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add folder'));
      await tester.pumpAndSettle();
    }
    if (scanNow) {
      await tester.tap(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.text('Discover repositories'),
            )
            .last,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }
    await _shoot(tester, key, name, settle: name != 'discovery_scanning');
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets(
    'discovery_setup',
    (tester) => discovery(tester, 'discovery_setup'),
  );

  testWidgets('discovery_scanning', (tester) {
    final never = Completer<DiscoveryResults>();
    return discovery(
      tester,
      'discovery_scanning',
      scanNow: true,
      scan: (scan, {required cancelled, required onProgress}) {
        onProgress((
          currentPath: '~/Work/acme-platform/services/billing',
          directories: 142,
          found: 7,
          excluded: 18,
          folderCounts: {'~/Projects': 3, '~/Work': 4},
        ));
        return never.future;
      },
    );
  });

  testWidgets(
    'discovery_results',
    (tester) => discovery(
      tester,
      'discovery_results',
      scanNow: true,
      scan: (scan, {required cancelled, required onProgress}) async => (
        checkouts: [
          _found('~/Work/acme-billing-api', 'acme-billing-api'),
          _found('~/Projects/cli-runner', 'cli-runner', branch: 'feature/auth'),
          _found(
            '~/Work/mobile-companion',
            'mobile-companion',
            branch: 'develop',
          ),
          _found('/demo/workspace-api', 'workspace-api'),
        ],
        skipped: 0,
      ),
    ),
  );

  testWidgets('sync_error', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final key = await _open(
      tester,
      size: const Size(760, 900),
      demo: true,
      sync: _FailingSync(),
    );
    await tester.tap(find.widgetWithText(Tab, 'Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Synchronize workspace-api'));
    await tester.pumpAndSettle();
    await _shoot(tester, key, 'sync_error');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('add_credential', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final key = await _open(tester, size: const Size(760, 900), demo: true);
    await tester.tap(find.widgetWithText(Tab, 'Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await _shoot(tester, key, 'add_credential');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('onboarding', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 760);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: workspaceTheme(Brightness.light),
          home: OnboardingPage(
            store: WorkspaceStore(MemoryWorkspaceStorage()),
            tools: _Tools(),
            backgroundFetchAvailable: true,
            chooseDirectory: () async => '/demo',
            complete: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    var step = 1;
    while (true) {
      await _shoot(tester, key, 'onboarding_$step');
      final next = find.text('Continue');
      if (next.evaluate().isEmpty) break;
      await tester.tap(next);
      await tester.pumpAndSettle();
      step++;
    }
    debugDefaultTargetPlatformOverride = null;
  });

  for (final tab in ['Accounts', 'Repositories', 'Settings']) {
    testWidgets('dark_${tab.toLowerCase()}', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final key = await _open(tester);
      await tester.tap(find.widgetWithText(Tab, tab));
      await _shoot(tester, key, 'dark_${tab.toLowerCase()}');
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('dark_clone', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final key = await _open(tester, size: const Size(760, 900), demo: true);
    await tester.tap(find.widgetWithText(Tab, 'Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clone'));
    await _shoot(tester, key, 'dark_clone');
    debugDefaultTargetPlatformOverride = null;
  });
}

class _Tools implements SetupTools {
  @override
  Future<SetupStatus> check() async => {
    SetupTool.git: 'git version 2.54',
    SetupTool.manager: null,
  };

  @override
  bool canInstall(SetupTool tool) => true;

  @override
  Future<void> install(SetupTool tool) async {}

  @override
  Future<void> openInstructions(SetupTool tool) async {}
}
