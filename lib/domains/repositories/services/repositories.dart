import 'package:flutter/foundation.dart';

import '../../accounts/contracts/account_repository.dart';
import '../../accounts/contracts/hosted_account_access.dart';
import '../../storage/services/workspace_store.dart';
import '../contracts/repository_discovery.dart';
import '../models/catalog_repository.dart';
import '../models/checkout.dart';
import '../models/git_remote.dart';

class Repositories extends ChangeNotifier {
  Repositories(
    this.store,
    this.discovery, {
    this.accounts,
    this.hostedAccess,
    this.validateCheckout,
  });
  final WorkspaceStore store;
  final RepositoryDiscovery discovery;
  final AccountRepository? accounts;
  final HostedAccountAccess? hostedAccess;
  final ValidateCheckout? validateCheckout;
  Set<String> verifiedAccounts = {};

  List<String> get roots =>
      (store.get<List<dynamic>>('roots') ?? []).cast<String>();
  Future<void> register(Checkout repo, {String? accountId}) =>
      registerAll([repo], accountId: accountId);

  Future<void> registerAll(
    List<Checkout> repositories, {
    String? accountId,
  }) async {
    if (repositories.isEmpty) return;
    try {
      await store.change((data) {
        final paths = (data['registeredCheckouts'] as List<dynamic>?) ?? [];
        data['registeredCheckouts'] = {
          ...paths,
          for (final checkout in repositories) checkout.path,
        }.toList();
        if (accountId != null &&
            (data['accounts'] as List<dynamic>? ?? []).any(
              (item) => item['id'] == accountId,
            )) {
          final bindings = (data['remoteAccounts'] as List<dynamic>?) ?? [];
          final selected = accounts?.find(accountId);
          for (final checkout in repositories) {
            for (final remote in checkout.remotes) {
              if (remote.name != 'origin' ||
                  selected?.matchesGitRemote(remote.url) != true) {
                continue;
              }
              bindings.removeWhere(
                (item) =>
                    item['path'] == checkout.path &&
                    item['remote'] == remote.name,
              );
              bindings.add({
                'path': checkout.path,
                'remote': remote.name,
                'url': remote.url,
                'accountId': accountId,
              });
            }
          }
          data['remoteAccounts'] = bindings;
        }
      });
    } catch (_) {
      throw StateError('Could not save the repository links.');
    }
    await _activeLocalScan;
    final merged = {
      for (final checkout in checkouts) checkout.path: checkout,
      for (final checkout in repositories) checkout.path: checkout,
    };
    checkouts = merged.values.toList();
    if (!_disposed) notifyListeners();
  }

  List<Checkout> checkouts = [];
  List<CatalogRepository> catalog = [];
  List<CatalogRepository> get clonable {
    final downloaded = {
      for (final checkout in checkouts)
        for (final remote in checkout.remotes) ?identifyRemote(remote.url),
    };
    return catalog
        .where((repo) => !downloaded.contains(identifyRemote(repo.url)))
        .toList();
  }

  List<String> hostedWarnings = [];
  List<String> warnings = [];
  Future<void>? _activeRefresh;
  Future<List<String>>? _activeLocalScan;
  bool _disposed = false;

  bool get refreshing => _activeRefresh != null;

  Future<void> refresh() {
    if (_disposed) return Future.value();
    if (_activeRefresh case final active?) return active;
    final refresh = _activeRefresh = Future<void>.microtask(_discover);
    notifyListeners();
    return refresh;
  }

  Future<void> refreshAfterGitOperation() async {
    await _activeRefresh;
    await refresh();
  }

  Future<void> _discover() async {
    try {
      if (_disposed) return;
      var localWarnings = <String>[];
      void updateWarnings() {
        warnings = [...localWarnings, ...hostedWarnings];
        if (!_disposed) notifyListeners();
      }

      final local = _activeLocalScan = _discoverLocal();
      final hosted = _discoverHosted().then((result) {
        hostedWarnings = result;
        updateWarnings();
      });
      await local.then((result) {
        localWarnings = result;
        _activeLocalScan = null;
        updateWarnings();
      });
      await hosted;
    } finally {
      _activeRefresh = null;
      if (!_disposed) notifyListeners();
    }
  }

  Future<List<String>> _discoverLocal() async {
    try {
      final linked = (store.get<List<dynamic>>('registeredCheckouts') ?? [])
          .cast<String>();
      final validate = validateCheckout;
      final result = await discovery.discover(
        [...roots, if (validate == null) ...linked],
        recursive: store.get<bool>('recursive') ?? true,
        excludes: (store.get<List<dynamic>>('excludes') ?? []).cast<String>(),
      );
      final found = {
        for (final checkout in result.checkouts) checkout.path: checkout,
      };
      final scanWarnings = [...result.warnings];
      if (validate != null) {
        for (final path in linked) {
          if (found.containsKey(path)) continue;
          try {
            final checkout = await validate(path);
            found[checkout.path] = checkout;
          } catch (_) {
            scanWarnings.add('Could not read linked repository at $path.');
          }
        }
      }
      checkouts = found.values.toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      return scanWarnings;
    } catch (_) {
      return [
        'Could not refresh local repositories. Check Git and your monitored folders.',
      ];
    }
  }

  Future<List<String>> _discoverHosted() async {
    final access = hostedAccess;
    final accountRepository = accounts;
    if (access == null || accountRepository == null) return [];
    final repositories = <String, CatalogRepository>{};
    final verified = <String>{};
    final warnings = <String>[];
    for (final account in accountRepository.all) {
      if (!access.supports(account)) {
        warnings.add(
          '${account.label}: Hosted listing is unavailable for this provider or authentication method.',
        );
        continue;
      }
      try {
        final result = await access.listRepositories(account);
        verified.add(account.id);
        for (final repo in result.repositories) {
          final key = account.usesGitHubHttps
              ? repo.url.toLowerCase()
              : repo.url;
          final existing = repositories[key];
          repositories[key] = CatalogRepository(
            repo.name,
            repo.url,
            {...?existing?.accountIds, ...repo.accountIds}.toList(),
          );
        }
        if (result.restricted) {
          warnings.add(
            '${account.label}: Some organization repositories require GitHub SSO authorization.',
          );
        }
      } on HostedAccountFailure catch (error) {
        warnings.add('${account.label}: ${error.message}');
      } catch (_) {
        warnings.add(
          '${account.label}: Could not verify the account or load its repositories.',
        );
      }
    }
    verifiedAccounts = verified;
    catalog = repositories.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return warnings;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
