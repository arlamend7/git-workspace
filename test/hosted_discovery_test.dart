import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_discovery.dart';
import 'package:git_workspace/domains/repositories/models/discovery_result.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/git_remote.dart';
import 'package:git_workspace/domains/repositories/services/repositories.dart';
import 'package:git_workspace/domains/repositories/services/repository_credential_filter.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

GitAccount _account(String username, {String provider = 'GitHub'}) =>
    GitAccount(
      id: username,
      provider: provider,
      host: provider == 'GitHub' ? 'github.com' : 'gitlab.com',
      label: username,
      username: username,
      method: 'System Git',
    );

class _HostedAccess implements HostedAccountAccess {
  final checked = <String>[];

  @override
  bool supports(GitAccount account) => account.provider == 'GitHub';

  @override
  Future<void> signIn(GitAccount account) async {}

  @override
  Future<void> verify(GitAccount account) async {}

  @override
  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account) async {
    checked.add(account.id);
    if (account.id == 'expired') {
      throw const HostedAccountFailure('Sign in again.');
    }
    return (
      repositories: [
        CatalogRepository(
          'org/shared',
          account.id == 'work'
              ? 'git@github.com:Org/Shared.git'
              : 'https://github.com/org/shared.git',
          [account.id],
        ),
      ],
      restricted: account.id == 'work',
    );
  }
}

class _UnexpectedLocalScan implements RepositoryDiscovery {
  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) => throw StateError('Hosted refresh must not request a local scan');
}

void main() {
  test('remote identity recognizes documented hosted transport endpoints', () {
    expect(
      identifyRemote('ssh://git@ssh.github.com:443/Owner/Repo.git'),
      identifyRemote('https://github.com/owner/repo'),
    );
    expect(
      identifyRemote('ssh://git@ssh.github.com:2222/Owner/Repo.git'),
      isNot(identifyRemote('https://github.com/owner/repo')),
    );
    expect(
      identifyRemote('git@ssh.dev.azure.com:v3/org/Project/Repository'),
      identifyRemote('https://dev.azure.com/org/Project/_git/Repository'),
    );
    expect(
      identifyRemote('git@ssh.dev.azure.com:v3/org/Other/Repository'),
      isNot(
        identifyRemote('https://dev.azure.com/org/Project/_git/Repository'),
      ),
    );
    expect(identifyRemote(r'C:\sources\repo.git'), isNull);
    expect(
      identifyRemote('https://example.test/org/repo?token=hidden'),
      isNull,
    );
    expect(
      identifyRemote('https://someone:secret@example.test/org/repo'),
      isNull,
    );
  });
  test(
    'authentication refresh updates the catalog independently of local scan',
    () async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = WorkspaceAccountRepository(store);
      final service = Repositories(
        store,
        _UnexpectedLocalScan(),
        accounts: accounts,
        hostedAccess: _HostedAccess(),
      );
      addTearDown(store.dispose);
      addTearDown(service.dispose);
      await accounts.save(_account('work'));
      await service.refreshHosted();
      expect(service.catalog.single.accountIds, ['work']);
      expect(service.warnings, everyElement(contains('SSO')));
      await accounts.remove('work');
      await service.refreshHosted();
      expect(service.catalog, isEmpty);
      expect(service.warnings, isEmpty);
    },
  );

  test(
    'merges accessible repositories and reports per-account failures',
    () async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = WorkspaceAccountRepository(store);
      final hosted = _HostedAccess();
      final repositories = Repositories(
        store,
        const MemoryDiscovery(),
        accounts: accounts,
        hostedAccess: hosted,
      );
      addTearDown(store.dispose);
      addTearDown(repositories.dispose);
      for (final account in [
        _account('personal'),
        _account('expired'),
        _account('work'),
        _account('other', provider: 'GitLab'),
      ]) {
        await accounts.save(account);
      }

      await repositories.refresh();

      expect(hosted.checked, ['personal', 'expired', 'work']);
      expect(repositories.verifiedAccounts, {'personal', 'work'});
      expect(repositories.catalog.single.accountIds, ['personal', 'work']);
      expect(repositories.catalog.single.url, startsWith('https://'));
      expect(repositories.warnings, [
        'expired: Sign in again.',
        contains('work: Some organization repositories require GitHub SSO'),
        contains('other: Hosted listing is unavailable'),
      ]);
    },
  );

  test(
    'links equivalent remotes without merging forks or selecting credentials',
    () async {
      final storage = MemoryWorkspaceStorage();
      final store = WorkspaceStore(storage);
      final accounts = WorkspaceAccountRepository(store);
      final service = Repositories(
        store,
        const MemoryDiscovery(),
        accounts: accounts,
      );
      addTearDown(store.dispose);
      addTearDown(service.dispose);
      service.catalog = const [
        CatalogRepository('fork/project', 'https://github.com/fork/project', [
          'one',
        ]),
        CatalogRepository(
          'source/project',
          'https://github.com/source/project',
          ['two'],
        ),
      ];
      const checkout = Checkout(
        path: '/projects/project',
        name: 'project',
        branch: null,
        changedFiles: 0,
        remotes: [
          GitRemote('origin', 'git@github.com:Fork/Project.git'),
          GitRemote('upstream', 'https://github.com/source/project.git'),
          GitRemote('other', 'https://example.invalid/fork/project.git'),
        ],
      );
      expect(service.hostedLinks(checkout), {
        'origin': 'fork/project',
        'upstream': 'source/project',
      });
      expect(service.clonable, hasLength(2));
      await service.register(checkout);
      expect(service.clonable, isEmpty);
      expect(store.get<List<dynamic>>('remoteAccounts'), isNull);

      final reloaded = WorkspaceStore(storage);
      final offline = Repositories(reloaded, const MemoryDiscovery());
      addTearDown(reloaded.dispose);
      addTearDown(offline.dispose);
      await reloaded.load();
      expect(offline.hostedLinks(checkout), {
        'origin': 'github.com/fork/project',
        'upstream': 'github.com/source/project',
      });
      const updated = Checkout(
        path: '/projects/project',
        name: 'project',
        branch: null,
        changedFiles: 0,
        remotes: [
          GitRemote('origin', 'https://github.com/someone-else/project.git'),
        ],
      );
      expect(offline.hostedLinks(updated), isEmpty);
    },
  );

  test(
    'credential filters distinguish effective local access and catalog access',
    () async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final accounts = WorkspaceAccountRepository(store);
      await accounts.save(_account('work'), asDefault: true);
      await accounts.save(_account('personal'));
      final filter = RepositoryCredentialFilter(accounts);
      const checkout = Checkout(
        path: '/project',
        name: 'project',
        branch: null,
        changedFiles: 0,
        remotes: [
          GitRemote('origin', 'https://github.com/org/project.git'),
          GitRemote('upstream', 'git@github.com:source/project.git'),
        ],
      );
      const origin = (
        path: '/project',
        name: 'origin',
        url: 'https://github.com/org/project.git',
      );
      final work = RepositoryCredentialFilter.forAccount('work');
      final personal = RepositoryCredentialFilter.forCredential(
        'personal',
        'personal',
      );
      final system = RepositoryCredentialFilter.forRelationship(
        CredentialRelationship.system,
      );
      expect(filter.forCheckout(checkout), containsAll([work, system]));
      expect(filter.forCheckout(checkout), isNot(contains(personal)));
      await accounts.assignAccount(origin, 'personal');
      expect(filter.forCheckout(checkout), containsAll([personal, system]));
      expect(filter.forCheckout(checkout), isNot(contains(work)));
      const online = CatalogRepository(
        'org/project',
        'https://github.com/org/project.git',
        ['work'],
      );
      expect(filter.forCatalog(online), contains(work));
      expect(filter.forCatalog(online), isNot(contains(personal)));
      await accounts.remove('work');
      expect(filter.forCatalog(online), isEmpty);
    },
  );

  test(
    'a later hosted refresh saves registered matches and retains them offline',
    () async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = WorkspaceAccountRepository(store);
      final repositories = Repositories(
        store,
        _UnexpectedLocalScan(),
        accounts: accounts,
        hostedAccess: _HostedAccess(),
      );
      addTearDown(store.dispose);
      addTearDown(repositories.dispose);
      const checkout = Checkout(
        path: '/projects/shared',
        name: 'shared',
        branch: null,
        changedFiles: 0,
        remotes: [GitRemote('origin', 'git@github.com:org/shared.git')],
      );
      await repositories.register(checkout);
      expect(repositories.hostedLinks(checkout), isEmpty);
      await accounts.save(_account('personal'));
      await repositories.refreshHosted();
      expect(repositories.hostedLinks(checkout), {'origin': 'org/shared'});
      expect(
        store.get<Map<String, dynamic>>('hostedCheckoutLinks'),
        isNotEmpty,
      );
      await accounts.remove('personal');
      await repositories.refreshHosted();
      expect(repositories.hostedLinks(checkout), {
        'origin': 'github.com/org/shared',
      });
      expect(store.get<List<dynamic>>('remoteAccounts'), isNull);
    },
  );

  test(
    'discovery opt-out survives a hosted refresh and can be linked explicitly',
    () async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = WorkspaceAccountRepository(store);
      final repositories = Repositories(
        store,
        _UnexpectedLocalScan(),
        accounts: accounts,
        hostedAccess: _HostedAccess(),
      );
      addTearDown(store.dispose);
      addTearDown(repositories.dispose);
      const checkout = Checkout(
        path: '/projects/shared',
        name: 'shared',
        branch: null,
        changedFiles: 0,
        remotes: [GitRemote('origin', 'git@github.com:org/shared.git')],
      );
      await accounts.save(_account('personal'));
      await repositories.refreshHosted();

      await repositories.registerAll([checkout], autoLinkHosted: false);
      await repositories.refreshHosted();
      expect(repositories.matchesHosted(checkout), isTrue);
      expect(repositories.hostedLinks(checkout), isEmpty);
      expect(
        repositories.clonable.any((repo) => repo.name == 'org/shared'),
        isTrue,
      );

      await repositories.register(checkout);
      expect(repositories.hostedLinks(checkout), {'origin': 'org/shared'});
      expect(
        repositories.clonable.any((repo) => repo.name == 'org/shared'),
        isFalse,
      );
    },
  );

  test(
    'clonable results are reused until catalog or checkout metadata changes',
    () {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final repositories = Repositories(store, const MemoryDiscovery());
      addTearDown(store.dispose);
      addTearDown(repositories.dispose);
      const hosted = CatalogRepository(
        'org/project',
        'https://github.com/org/project.git',
        [],
      );
      repositories.catalog = [hosted];
      final result = repositories.clonable;
      expect(result, [hosted]);
      expect(repositories.clonable, same(result));
      repositories.checkouts = const [
        Checkout(
          path: '/repo',
          name: 'project',
          branch: null,
          changedFiles: 0,
          remotes: [GitRemote('origin', 'git@github.com:org/project.git')],
        ),
      ];
      expect(repositories.clonable, isEmpty);
      repositories.checkouts = [];
      expect(repositories.clonable, [hosted]);
      repositories.catalog = [];
      expect(repositories.clonable, isEmpty);
    },
  );
}
