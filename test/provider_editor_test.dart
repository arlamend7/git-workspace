import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/accounts/browser_auth.dart';
import 'package:git_workspace/data/accounts/desktop_account_access.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_provider.dart';
import 'package:material_ui/material_ui.dart';

import 'provider_fixtures.dart';

class _MissingManager extends FixtureGit {
  @override
  Future<String?> credentialManagerVersion() async => null;
}

void main() {
  testWidgets('Azure OAuth discovers accounts without an organization field', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1050);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final api = AzureApi()..names = ['one', 'two'];
    final git = FixtureGit();
    var logins = 0;
    final access = DesktopAccountAccess(
      git,
      request: api.call,
      browser: BrowserAuth(
        clients: {},
        azureLogin: () async {
          logins++;
          if (logins == 1) {
            throw const HostedAccountFailure('Sign-in canceled.');
          }
          return secret;
        },
      ),
    );
    final storage = MemoryWorkspaceStorage();
    await tester.pumpWidget(
      WorkspaceApp(storage: storage, hostedAccountAccess: access),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('Add');
    await tap('GitHub (github.com)');
    await tap('Azure DevOps (dev.azure.com)');
    expect(find.text('Organization'), findsNothing);
    await tap('Use one organization');
    expect(find.text('Organization'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'old');
    await tap('Discover all organizations');
    expect(find.text('Organization'), findsNothing);
    await tap('Access Token');
    expect(find.text('Organization'), findsOneWidget);
    expect(find.text('Use one organization'), findsNothing);
    await tap('OAuth');
    expect(find.text('Organization'), findsNothing);
    await tap('Sign in with Microsoft');
    expect(find.text('Sign-in canceled.'), findsOneWidget);
    expect(git.vault, isEmpty);
    await tap('Sign in with Microsoft');
    expect(logins, 2);
    expect(find.text('Add credential'), findsNothing);
    expect(git.browserProvider, isNull);
    expect(git.vault, hasLength(1));
    expect(await storage.read(), isNot(contains(secret)));
    await tap('Repositories');
    expect(find.textContaining('Clonable (4)'), findsOneWidget);
    expect(api.calls.toSet(), {'one', 'two'});
  });

  testWidgets('missing GCM explains setup instead of offering a dead link', (
    tester,
  ) async {
    final git = _MissingManager();
    await tester.pumpWidget(
      WorkspaceApp(
        storage: MemoryWorkspaceStorage(),
        hostedAccountAccess: DesktopAccountAccess(git),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Install Git Credential Manager'),
      findsOneWidget,
    );
    expect(find.text('Sign in with GitHub'), findsNothing);
    expect(git.browserProvider, isNull);
  });

  for (final p in [
    GitProvider.github,
    GitProvider.azure,
    GitProvider.gitlab,
    GitProvider.bitbucket,
    GitProvider.gitlabSelfManaged,
    GitProvider.azureServer,
    GitProvider.codeberg,
    GitProvider.gitea,
    GitProvider.forgejo,
    GitProvider.bitbucketDataCenter,
    GitProvider.githubEnterprise,
  ]) {
    testWidgets('${p.label} editor connects and populates repository catalog', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 1200);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final oauth = {
        GitProvider.github,
        GitProvider.azure,
        GitProvider.gitlab,
        GitProvider.bitbucket,
        GitProvider.githubEnterprise,
      }.contains(p);
      final draft = profile(p, oauth ? 'OAuth' : 'Access Token');
      final api = FixtureApi(draft);
      final storage = MemoryWorkspaceStorage();
      final access = DesktopAccountAccess(
        FixtureGit(),
        browser: BrowserAuth(clients: {}, configuredManagers: {}),
        request: api.call,
      );
      await tester.pumpWidget(
        WorkspaceApp(storage: storage, hostedAccountAccess: access),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String title) async {
        final target = find.text(title).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Add');
      if (p != GitProvider.github) {
        await tap('GitHub (github.com)');
        await tap(
          p.requiresInstance ? p.label : '${p.label} (${p.defaultHost})',
        );
      }
      expect(find.textContaining('Use an SSH key'), findsNothing);
      expect(find.text('SSH identity'), findsNothing);
      expect(find.text('Username'), findsNothing);
      expect(find.text('Repository URL'), findsNothing);
      if (p.requiresInstance || p == GitProvider.azure) {
        await tester.enterText(
          find.byType(TextFormField).first,
          p == GitProvider.azure ? 'company' : 'git.example.org/company',
        );
        await tester.pumpAndSettle();
      }
      if (oauth) {
        final link = p == GitProvider.azure
            ? 'Sign in with Microsoft'
            : 'Sign in with ${p.label}';
        expect(find.widgetWithText(TextButton, link), findsOneWidget);
        expect(find.byIcon(Icons.open_in_new), findsOneWidget);
        await tap('Access Token');
        expect(find.text(link), findsNothing);
        expect(find.textContaining('Use an SSH key'), findsNothing);
        expect(find.text('SSH identity'), findsNothing);
      }
      expect(find.text('Personal access token'), findsOneWidget);
      expect(find.byTooltip('Show token'), findsOneWidget);
      expect(find.text('Open token settings'), findsNothing);
      expect(find.byIcon(Icons.open_in_new), findsNothing);
      final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
      final tokenBottom = tester
          .getBottomLeft(find.byType(TextFormField).last)
          .dy;
      final extraText = find
          .descendant(
            of: find.byWidget(dialog.content!),
            matching: find.byType(Text),
          )
          .evaluate()
          .where((element) {
            final box = element.renderObject! as RenderBox;
            return box.localToGlobal(Offset.zero).dy >= tokenBottom;
          });
      expect(
        extraText,
        isEmpty,
        reason: 'The token should be the last field for ${p.label}',
      );
      await tap('Verify and connect');
      expect(find.text('This field is required.'), findsOneWidget);
      if (oauth) {
        await tap('OAuth');
        expect(find.byTooltip('Show token'), findsNothing);
        expect(find.textContaining('Use an SSH key'), findsNothing);
        expect(find.text('SSH identity'), findsNothing);
      } else {
        expect(find.text('OAuth'), findsNothing);
        await tester.enterText(find.byType(TextFormField).last, secret);
        await tester.pumpAndSettle();
      }
      await tap(
        oauth
            ? p == GitProvider.azure
                  ? 'Sign in with Microsoft'
                  : 'Sign in with ${p.label}'
            : 'Verify and connect',
      );
      expect(find.text('Add credential'), findsNothing);
      expect(await storage.read(), isNot(contains(secret)));
      await tap('Repositories');
      expect(api.second, isTrue);
      expect(find.textContaining('Clonable (2)'), findsOneWidget);
    });
  }
}
