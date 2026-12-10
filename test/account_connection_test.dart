import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:git_workspace/presentation/views/accounts/modals/account_connection_dialog.dart';
import 'package:material_ui/material_ui.dart';

class _Access implements HostedAccountAccess {
  var checks = 0;
  @override
  bool supports(GitAccount account) => true;
  @override
  Future<void> signIn(GitAccount account) async {}
  @override
  Future<void> verify(GitAccount account) async {
    if (checks++ == 0) throw const HostedAccountFailure('Sign in again.');
  }

  @override
  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account) => throw UnimplementedError();
}

void main() {
  testWidgets('reports failed verification and lets the user retry', (
    tester,
  ) async {
    final access = _Access();
    await tester.pumpWidget(
      MaterialApp(
        home: AccountConnectionDialog(
          access: access,
          account: const GitAccount(
            id: '1',
            provider: 'GitHub',
            host: 'github.com',
            label: 'Work',
            username: 'dev',
            method: 'System Git',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign in again.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Connected as dev@github.com.'), findsOneWidget);
    expect(access.checks, 2);
  });
}
