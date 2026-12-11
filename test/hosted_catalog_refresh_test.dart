import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:git_workspace/domains/repositories/services/hosted_catalog_refresh.dart';
import 'package:git_workspace/domains/repositories/services/repositories.dart';
import 'package:git_workspace/domains/settings/app_settings.dart';
import 'package:git_workspace/domains/settings/settings_service.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

class _Access implements HostedAccountAccess, HostedCatalogEligibility {
  final requests = <String>[];
  DateTime? cooldown;

  @override
  bool supports(GitAccount account) => true;

  @override
  bool supportsHostedCatalog(GitAccount account) => account.id == 'api';

  @override
  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account) async {
    requests.add(account.id);
    if (account.id == 'api' && cooldown != null) {
      throw HostedAccountFailure('Rate limited', retryAfter: cooldown);
    }
    return (
      repositories: [
        CatalogRepository(
          account.id,
          'https://github.com/test/${account.id}.git',
          [account.id],
        ),
      ],
      restricted: false,
    );
  }

  @override
  Future<void> signIn(GitAccount account) => throw UnimplementedError();

  @override
  Future<void> verify(GitAccount account) => throw UnimplementedError();
}

void main() {
  testWidgets(
    'catalog schedules API accounts only and respects cooldown and opt-out',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = WorkspaceAccountRepository(store);
      final settings = SettingsService(store);
      final access = _Access();
      final repositories = Repositories(
        store,
        const MemoryDiscovery(),
        accounts: accounts,
        hostedAccess: access,
      );
      final service = HostedCatalogRefresh(store, repositories);
      addTearDown(() {
        service.dispose();
        repositories.dispose();
        store.dispose();
      });

      for (final id in ['api', 'url']) {
        await accounts.save(
          GitAccount(
            id: id,
            provider: 'GitHub',
            label: id,
            username: id,
            host: 'github.com',
            method: 'System Git',
          ),
        );
      }
      await settings.write(AppSettings.autoRefreshCatalog, false);
      service.start();
      await tester.pump(const Duration(hours: 1));
      expect(access.requests, isEmpty);

      await repositories.refreshHosted();
      expect(access.requests, ['api', 'url']);
      await settings.write(AppSettings.autoRefreshCatalog, true);
      await settings.write(
        AppSettings.catalogInterval,
        FetchInterval.fiveMinutes,
      );
      await tester.pump(const Duration(minutes: 5));
      expect(access.requests, ['api', 'url', 'api']);
      expect(repositories.catalog.map((repo) => repo.name), ['api', 'url']);

      access.cooldown = DateTime.now().add(const Duration(hours: 1));
      await tester.pump(const Duration(minutes: 5));
      expect(access.requests, ['api', 'url', 'api', 'api']);
      await tester.pump(const Duration(minutes: 5));
      expect(access.requests, ['api', 'url', 'api', 'api']);
      expect(repositories.catalog.map((repo) => repo.name), ['url']);
      await settings.write(AppSettings.autoRefreshCatalog, false);
      await tester.pump(const Duration(hours: 1));
      expect(access.requests, ['api', 'url', 'api', 'api']);
    },
  );
}
