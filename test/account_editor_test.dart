import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/authenticated_identity.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/accounts/models/ssh_identity.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:material_ui/material_ui.dart';

class _ManagedAccess implements HostedAccountAccess, ManagedTokenAccess {
  String? token;
  final verified = <String>[];
  final signedIn = <String>[];

  @override
  bool supports(GitAccount account) => account.usesGitHubHttps;

  @override
  Future<void> storeToken(GitAccount account, String token) async {
    this.token = token;
  }

  @override
  Future<void> removeToken(GitAccount account) async {
    token = null;
  }

  @override
  Future<void> verify(GitAccount account) async => verified.add(account.id);

  @override
  Future<void> signIn(GitAccount account) async => signedIn.add(account.id);

  @override
  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account) async =>
      (repositories: <CatalogRepository>[], restricted: false);
}

class _IdentityAccess extends _ManagedAccess implements AccountIdentityAccess {
  @override
  Future<AuthenticatedIdentity> authenticateIdentity(
    GitAccount account, {
    required bool interactive,
  }) async =>
      const AuthenticatedIdentity.user(id: '456', username: 'Test-Work');

  @override
  Future<AuthenticatedIdentity> storeTokenAndIdentify(
    GitAccount account,
    String token,
  ) async {
    await storeToken(account, token);
    return authenticateIdentity(account, interactive: false);
  }
}

class _SshAccess extends _ManagedAccess implements SshIdentityAccess {
  @override
  Future<List<SshIdentity>> discoverSshIdentities() async => const [
    SshIdentity(
      fingerprint: 'SHA256:test',
      algorithm: 'ED25519',
      comment: 'work',
      keyPath: '/home/person/.ssh/id_ed25519',
    ),
  ];

  final generated = <String>[];

  @override
  Future<SshIdentity> inspectSshKey(String privateKeyPath) async => SshIdentity(
    fingerprint: 'SHA256:picked',
    algorithm: 'ED25519',
    comment: 'picked',
    keyPath: privateKeyPath,
  );

  @override
  Future<SshIdentity> generateSshKey({
    required String fileName,
    required String comment,
    bool rsa = false,
  }) async {
    generated.add('$fileName|$comment|${rsa ? 'rsa' : 'ed25519'}');
    return SshIdentity(
      fingerprint: 'SHA256:generated',
      algorithm: rsa ? 'RSA' : 'ED25519',
      comment: comment,
      keyPath: '/home/person/.ssh/$fileName',
    );
  }

  @override
  Future<String> readSshPublicKey(String privateKeyPath) async =>
      'ssh-ed25519 AAAATESTKEY comment';
}

class _UnavailableStorage extends MemoryWorkspaceStorage {
  @override
  Future<void> write(String data) async => throw Exception('Write failed');
}

void main() {
  testWidgets('OAuth verifies the identity before allowing a new credential', (
    tester,
  ) async {
    await tester.pumpWidget(
      WorkspaceApp(hostedAccountAccess: _IdentityAccess()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OAuth'));
    await tester.pumpAndSettle();

    expect(find.text('Personal access token'), findsNothing);
    expect(find.text('Instance URL'), findsNothing);
    expect(find.text('Repository URL'), findsNothing);
    final submit = find.widgetWithText(FilledButton, 'Add credential');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('Connect with GitHub'));
    await tester.pumpAndSettle();
    expect(find.text('Connected as Test-Work'), findsOneWidget);
    expect(find.text('Reconnect'), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Test-Work'), findsOneWidget);
  });

  testWidgets('SSH key lookup only displays public identity information', (
    tester,
  ) async {
    await tester.pumpWidget(WorkspaceApp(hostedAccountAccess: _SshAccess()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SSH Key'));
    await tester.pumpAndSettle();
    expect(find.text('id_ed25519'), findsOneWidget);
    expect(find.textContaining('/home/person'), findsNothing);
    expect(find.text('Ed25519 · Key file'), findsOneWidget);
    await tester.tap(find.text('Access Token'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SHA256:test'), findsNothing);
  });

  testWidgets('an SSH key can be chosen, browsed to and generated', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 2600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final access = _SshAccess();
    await tester.pumpWidget(
      WorkspaceApp(
        hostedAccountAccess: access,
        chooseKeyFile: () async => '/home/person/.ssh/id_picked',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SSH Key'));
    await tester.pumpAndSettle();
    expect(find.text('Using system SSH / agent'), findsOneWidget);

    await tester.tap(find.text('id_ed25519'));
    await tester.pumpAndSettle();
    expect(find.text('id_ed25519'), findsWidgets);

    final browse = find.text('Browse private key file…');
    await tester.ensureVisible(browse);
    await tester.tap(browse);
    await tester.pumpAndSettle();
    expect(find.text('id_picked'), findsOneWidget);

    final generate = find.text('Generate key');
    await tester.ensureVisible(generate);
    await tester.tap(generate);
    await tester.pumpAndSettle();
    final create = find.text('Create key');
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(access.generated.single, startsWith('id_ed25519_git_workspace|'));
    expect(find.text('ssh-ed25519 AAAATESTKEY comment'), findsOneWidget);
    expect(find.text('Copy public key'), findsOneWidget);
  });

  testWidgets('a new token is discarded if the profile cannot be saved', (
    tester,
  ) async {
    final access = _ManagedAccess();
    await tester.pumpWidget(
      WorkspaceApp(storage: _UnavailableStorage(), hostedAccountAccess: access),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'test-work');
    await tester.enterText(find.byType(TextFormField).at(1), 'test-token');
    await tester.tap(find.widgetWithText(FilledButton, 'Verify and connect'));
    await tester.pumpAndSettle();
    expect(access.token, isNull);
    expect(
      find.text(
        'Could not save the account. Check workspace storage and try again.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'add validates fields, persists an account, and edit can cancel',
    (tester) async {
      await tester.pumpWidget(const WorkspaceApp());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      final submit = find.descendant(
        of: dialog,
        matching: find.widgetWithText(FilledButton, 'Add credential'),
      );
      expect(dialog, findsOneWidget);
      expect(find.text('Accounts & Credentials'), findsOneWidget);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('This field is required.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'work-dev');
      await tester.tap(find.text('SSH Key'));
      await tester.pumpAndSettle();
      expect(
        find.text('Uses keys from your SSH configuration and agent.'),
        findsOneWidget,
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('work-dev'), findsOneWidget);
      await tester.tap(find.byTooltip('Actions for work-dev'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit account'));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(find.text('Edit credential'), findsOneWidget);
      expect(
        find.text('Set as default for this host in Git Workspace'),
        findsNothing,
      );
      await tester.tap(find.text('OAuth'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'Unsaved');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved'), findsNothing);
      expect(find.text('work-dev'), findsOneWidget);
      await tester.tap(find.byTooltip('Actions for work-dev'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('work-dev'), findsOneWidget);
      await tester.tap(find.byTooltip('Actions for work-dev'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove account'));
      await tester.pumpAndSettle();
      expect(find.text('No Git accounts added.'), findsOneWidget);
    },
  );

  testWidgets(
    'provider presets are visible and personal access tokens stay out of workspace storage',
    (tester) async {
      final storage = MemoryWorkspaceStorage();
      final access = _IdentityAccess();
      await tester.pumpWidget(
        WorkspaceApp(storage: storage, hostedAccountAccess: access),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GitHub (github.com)').last);
      await tester.pumpAndSettle();
      expect(find.text('Azure DevOps (dev.azure.com)'), findsOneWidget);
      expect(find.text('Bitbucket (bitbucket.org)'), findsOneWidget);
      expect(find.text('GitLab (gitlab.com)'), findsOneWidget);
      await tester.tap(find.text('GitHub (github.com)').last);
      await tester.pumpAndSettle();
      const placeholderToken = 'synthetic-token-for-widget-test';
      expect(find.text('Username'), findsNothing);
      expect(find.text('Instance URL'), findsNothing);
      await tester.enterText(find.byType(TextFormField), placeholderToken);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).obscureText,
        isTrue,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Verify and connect'),
        ),
      );
      await tester.pumpAndSettle();
      expect(access.token, placeholderToken);
      expect(find.text('Test-Work'), findsOneWidget);
      final saved = jsonDecode((await storage.read())!) as Map<String, dynamic>;
      final account = (saved['accounts'] as List<dynamic>).single;
      expect(account['identity'], containsPair('id', '456'));
      expect(account['username'], 'Test-Work');
      expect(await storage.read(), isNot(contains(placeholderToken)));
    },
  );
  testWidgets('account actions stay aligned and use the selected credential', (
    tester,
  ) async {
    final storage = MemoryWorkspaceStorage();
    final access = _ManagedAccess();
    Object profile(String id, String label, String method) => {
      'id': id,
      'label': label,
      'provider': 'GitHub',
      'host': 'github.com',
      'username': id,
      'method': method,
    };
    await storage.write(
      jsonEncode({
        'version': 1,
        'accounts': [
          profile('personal', 'Personal GitHub', 'Access Token'),
          profile('work', 'Professional GitHub', 'System Git'),
        ],
        'accountDefaults': {'github.com': 'personal'},
      }),
    );
    await tester.pumpWidget(
      WorkspaceApp(storage: storage, hostedAccountAccess: access),
    );
    await tester.pumpAndSettle();
    expect(find.text('API verified'), findsNWidgets(2));
    final personalCard = find.byKey(const ValueKey('personal'));
    final defaultBadge = find.descendant(
      of: personalCard,
      matching: find.text('Default'),
    );
    final group = find.byTooltip('Actions for Personal GitHub');
    expect(
      tester.getCenter(defaultBadge).dy,
      closeTo(tester.getCenter(group).dy, 1),
    );
    expect(
      tester
          .getCenter(
            find.descendant(
              of: personalCard,
              matching: find.byIcon(Icons.code),
            ),
          )
          .dy,
      closeTo(tester.getCenter(group).dy, 1),
    );

    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('work')),
        matching: find.text('Default'),
      ),
      findsOneWidget,
    );
    expect(
      jsonDecode((await storage.read())!)['accountDefaults']['github.com'],
      'work',
    );

    Future<void> activate(String account, String action) async {
      await tester.tap(find.byTooltip('Actions for $account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await activate('Professional GitHub', 'Test connection');
    expect(access.verified, ['work']);
    expect(find.text('Connected as work@github.com.'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await activate('Professional GitHub', 'Reauthenticate');
    expect(access.signedIn, ['work']);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await activate('Personal GitHub', 'Reauthenticate');
    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isTrue,
    );
    await tester.enterText(find.byType(TextField), 'replacement-test-token');
    await tester.pump();
    await tester.tap(find.text('Update token'));
    await tester.pumpAndSettle();
    expect(access.token, 'replacement-test-token');
    expect(await storage.read(), isNot(contains('replacement-test-token')));
    expect(find.text('Connected as personal@github.com.'), findsOneWidget);
  });
}
