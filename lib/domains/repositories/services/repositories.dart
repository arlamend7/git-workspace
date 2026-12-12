import '../../settings/app_settings.dart';
import '../../settings/settings_service.dart';

import 'package:flutter/foundation.dart';

import '../../accounts/contracts/account_repository.dart';
import '../../accounts/contracts/hosted_account_access.dart';
import '../../storage/services/workspace_store.dart';
import '../contracts/repository_discovery.dart';
import '../models/catalog_repository.dart';
import '../models/checkout.dart';
import '../models/discovery_result.dart';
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
      SettingsService(store).read(AppSettings.monitoredFolders);
  Set<String> get registeredPaths =>
      (store.get<List<dynamic>>('registeredCheckouts') ?? const [])
          .whereType<String>()
          .toSet();

  bool matchesHosted(Checkout checkout) => checkout.remotes.any(
    (remote) => _catalogIndex.containsKey(identifyRemote(remote.url)),
  );

  Future<void> register(Checkout repo, {String? accountId}) =>
      registerAll([repo], accountId: accountId);

  Future<void> registerAll(
    List<Checkout> repositories, {
    String? accountId,
    bool autoLinkHosted = true,
  }) async {
    if (repositories.isEmpty) return;
    try {
      await store.change((data) {
        final paths = (data['registeredCheckouts'] as List<dynamic>?) ?? [];
        data['registeredCheckouts'] = {
          ...paths,
          for (final checkout in repositories) checkout.path,
        }.toList();
        final localOnly =
            (data['manualHostedLinkPaths'] as List<dynamic>? ?? [])
                .whereType<String>()
                .toSet();
        for (final checkout in repositories) {
          if (autoLinkHosted) {
            localOnly.remove(checkout.path);
          } else {
            localOnly.add(checkout.path);
          }
        }
        if (localOnly.isNotEmpty || data.containsKey('manualHostedLinkPaths')) {
          data['manualHostedLinkPaths'] = localOnly.toList();
        }
        _updateHostedLinks(data, repositories);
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

  List<Checkout> _checkouts = const [];
  List<CatalogRepository>? _clonable;
  List<CatalogRepository> _catalog = const [];
  Map<RemoteIdentity, CatalogRepository> _catalogIndex = const {};

  List<Checkout> get checkouts => _checkouts;

  set checkouts(List<Checkout> value) {
    _checkouts = List.unmodifiable(value);
    _clonable = null;
  }

  List<CatalogRepository> get catalog => _catalog;

  set catalog(List<CatalogRepository> value) {
    _catalog = List.unmodifiable(value);
    _clonable = null;
    _catalogIndex = {
      for (final repo in _catalog) ?identifyRemote(repo.url): repo,
    };
  }

  static List<Object?> _serializeIdentity(RemoteIdentity identity) => [
    identity.host,
    identity.port,
    identity.path,
  ];

  static bool _hasSavedIdentity(Object? saved, RemoteIdentity identity) =>
      saved is List && listEquals(saved, _serializeIdentity(identity));

  Map<String, List<Object?>> _confirmedLinks(
    Checkout checkout,
    Object? previous,
  ) => {
    for (final remote in checkout.remotes)
      if (identifyRemote(remote.url) case final identity?)
        if (_catalogIndex.containsKey(identity) ||
            (previous is Map &&
                _hasSavedIdentity(previous[remote.name], identity)))
          remote.name: _serializeIdentity(identity),
  };

  Set<String> get _manualHostedLinkPaths =>
      (store.get<List<dynamic>>('manualHostedLinkPaths') ?? const [])
          .whereType<String>()
          .toSet();

  void _updateHostedLinks(
    Map<String, dynamic> data,
    Iterable<Checkout> repositories,
  ) {
    final saved = (data['hostedCheckoutLinks'] as Map<String, dynamic>?) ?? {};
    final localOnly = (data['manualHostedLinkPaths'] as List<dynamic>? ?? [])
        .toSet();
    for (final checkout in repositories) {
      final links = localOnly.contains(checkout.path)
          ? const <String, List<Object?>>{}
          : _confirmedLinks(checkout, saved[checkout.path]);
      if (links.isEmpty) {
        saved.remove(checkout.path);
      } else {
        saved[checkout.path] = links;
      }
    }
    if (saved.isNotEmpty || data.containsKey('hostedCheckoutLinks')) {
      data['hostedCheckoutLinks'] = saved;
    }
  }

  Future<void> _reconcileRegisteredLinks() async {
    if (_disposed) return;
    final paths =
        store.get<List<dynamic>>('registeredCheckouts')?.toSet() ?? {};
    if (paths.isEmpty) return;
    final previous =
        store.get<Map<String, dynamic>>('hostedCheckoutLinks') ?? {};
    final localOnly = _manualHostedLinkPaths;
    final changed = checkouts
        .where((checkout) {
          if (!paths.contains(checkout.path) ||
              localOnly.contains(checkout.path)) {
            return false;
          }
          final old = previous[checkout.path];
          final links = _confirmedLinks(checkout, old);
          if (old is! Map) return links.isNotEmpty;
          return links.length != old.length ||
              links.entries.any((entry) {
                final value = old[entry.key];
                return value is! List || !listEquals(value, entry.value);
              });
        })
        .map((checkout) => checkout.path)
        .toSet();
    if (changed.isEmpty) return;
    try {
      await store.change((data) {
        final current =
            (data['registeredCheckouts'] as List<dynamic>?)?.toSet() ?? {};
        _updateHostedLinks(
          data,
          checkouts.where(
            (checkout) =>
                changed.contains(checkout.path) &&
                current.contains(checkout.path),
          ),
        );
      });
      _linkWarning = null;
    } catch (_) {
      _linkWarning = 'Could not save updated hosted repository links.';
    }
  }

  /// Exact matches in the current catalog, supplemented by confirmed links for
  /// registered checkouts whose remote identity has not changed.
  Map<String, String> hostedLinks(Checkout checkout) {
    if (_manualHostedLinkPaths.contains(checkout.path)) return const {};
    final saved = store.get<Map<String, dynamic>>('hostedCheckoutLinks');
    final previous = saved?[checkout.path];
    final links = <String, String>{};
    for (final remote in checkout.remotes) {
      final identity = identifyRemote(remote.url);
      if (identity == null) continue;
      final match = _catalogIndex[identity];
      if (match != null) {
        links[remote.name] = match.name;
      } else if (previous is Map &&
          _hasSavedIdentity(previous[remote.name], identity)) {
        final authority = identity.port == null
            ? identity.host
            : '${identity.host}:${identity.port}';
        links[remote.name] = '$authority/${identity.path}';
      }
    }
    return links;
  }

  List<CatalogRepository> get clonable => _clonable ??= _buildClonable();

  List<CatalogRepository> _buildClonable() {
    final localOnly = _manualHostedLinkPaths;
    final downloaded = {
      for (final checkout in checkouts)
        if (!localOnly.contains(checkout.path))
          for (final remote in checkout.remotes) ?identifyRemote(remote.url),
    };
    return List.unmodifiable(
      catalog.where((repo) => !downloaded.contains(identifyRemote(repo.url))),
    );
  }

  List<String> hostedWarnings = [];
  List<String> _localWarnings = [];
  String? _linkWarning;
  List<String> get warnings => [
    ..._localWarnings,
    ...hostedWarnings,
    ?_linkWarning,
  ];
  Future<void>? _activeRefresh;
  Future<List<String>>? _activeHostedScan;
  final _catalogRetryAfter = <String, DateTime>{};
  Future<List<String>>? _activeLocalScan;
  bool _disposed = false;
  bool _hasLocalSnapshot = false;

  bool get refreshing => _activeRefresh != null || _activeLocalScan != null;

  Future<void> refresh({bool scanMonitoredFolders = true}) {
    if (_disposed) return Future.value();
    if (_activeRefresh case final active?) return active;
    final refresh = _activeRefresh = Future<void>.microtask(
      () => _discover(scanMonitoredFolders: scanMonitoredFolders),
    );
    notifyListeners();
    return refresh;
  }

  Future<void> clearCache() async {
    while (!_disposed) {
      final active = _activeRefresh ?? _activeLocalScan ?? _activeHostedScan;
      if (active == null) break;
      await active;
    }
    if (_disposed) return;
    checkouts = [];
    catalog = [];
    _hasLocalSnapshot = false;
    _localWarnings = [];
    hostedWarnings = [];
    _linkWarning = null;
    notifyListeners();
  }

  Future<void> refreshAfterGitOperation({Iterable<String>? paths}) async {
    final validate = validateCheckout;
    if (paths == null || validate == null) {
      await _activeRefresh;
      await refresh();
      return;
    }
    final changed = paths.toSet();
    await _refreshLocalSlice(() async {
      final found = <String, Checkout>{};
      final warnings = <String>[];
      for (final path in changed) {
        _localWarnings.remove('Could not read repository at $path.');
        try {
          final checkout = await validate(path);
          found[checkout.path] = checkout;
        } catch (_) {
          warnings.add('Could not read repository at $path.');
        }
      }
      checkouts = [
        for (final checkout in checkouts)
          if (!changed.contains(checkout.path) &&
              !found.containsKey(checkout.path))
            checkout,
        ...found.values,
      ]..sort((a, b) => a.path.compareTo(b.path));
      return warnings;
    });
  }

  Future<void> refreshLocal({bool scanMonitoredFolders = true}) =>
      _refreshLocalSlice(
        () => _discoverLocal(scanMonitoredFolders: scanMonitoredFolders),
        replaceWarnings: true,
      );

  Future<void> refreshAddedRoot(String root) => _refreshLocalSlice(() {
    if (!roots.contains(root)) return Future.value(const []);
    return _hasLocalSnapshot
        ? _discoverLocal(addedRoot: root)
        : _discoverLocal();
  });

  Future<void> _refreshLocalSlice(
    Future<List<String>> Function() discover, {
    bool replaceWarnings = false,
  }) async {
    while (true) {
      final active = _activeRefresh ?? _activeLocalScan;
      if (active == null) break;
      await active;
    }
    if (_disposed) return;
    final local = _activeLocalScan = discover();
    notifyListeners();
    try {
      final warnings = await local;
      _localWarnings = replaceWarnings
          ? warnings
          : {..._localWarnings, ...warnings}.toList();
    } finally {
      _activeLocalScan = null;
    }
    await _reconcileRegisteredLinks();
    if (!_disposed) notifyListeners();
  }

  /// Called after authentication changes. Reuses the current local results.
  Future<void> refreshHosted({bool automatic = false}) async {
    if (automatic && _activeHostedScan != null) return;
    await _activeHostedScan;
    if (_disposed) return;
    hostedWarnings = await _loadHosted(automatic: automatic);
    await _reconcileRegisteredLinks();
    if (!_disposed) notifyListeners();
  }

  Future<List<String>> _loadHosted({bool automatic = false}) {
    return _activeHostedScan ??= _discoverHosted(automatic: automatic)
        .whenComplete(() {
          _activeHostedScan = null;
        });
  }

  Future<void> _discover({required bool scanMonitoredFolders}) async {
    try {
      await _activeLocalScan;
      if (_disposed) return;
      final local = _activeLocalScan = _discoverLocal(
        scanMonitoredFolders: scanMonitoredFolders,
      );
      final hosted = _loadHosted().then((result) {
        hostedWarnings = result;
        if (!_disposed) notifyListeners();
      });
      await local.then((result) {
        _localWarnings = result;
        _activeLocalScan = null;
        if (!_disposed) notifyListeners();
      });
      await hosted;
      await _reconcileRegisteredLinks();
    } finally {
      _activeRefresh = null;
      if (!_disposed) notifyListeners();
    }
  }

  Future<List<String>> _discoverLocal({
    String? addedRoot,
    bool scanMonitoredFolders = true,
  }) async {
    try {
      final linked = (store.get<List<dynamic>>('registeredCheckouts') ?? [])
          .cast<String>();
      final validate = validateCheckout;
      final scannedRoots = addedRoot != null
          ? [addedRoot]
          : [
              if (scanMonitoredFolders) ...roots,
              if (validate == null) ...linked,
            ];
      final result = !scanMonitoredFolders && scannedRoots.isEmpty
          ? const DiscoveryResult([])
          : await discovery.discover(
              scannedRoots,
              recursive: SettingsService(store).read(AppSettings.recursive),
              excludes: SettingsService(store)
                  .read(AppSettings.excludedFolders),
            );
      final found = {
        if (addedRoot != null)
          for (final checkout in checkouts) checkout.path: checkout,
        for (final checkout in result.checkouts) checkout.path: checkout,
      };
      final scanWarnings = [...result.warnings];
      if (validate != null && addedRoot == null) {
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
      _hasLocalSnapshot = true;
      return scanWarnings;
    } catch (_) {
      return [
        'Could not refresh local repositories. Check Git and your monitored folders.',
      ];
    }
  }

  Future<List<String>> _discoverHosted({required bool automatic}) async {
    final access = hostedAccess;
    final accountRepository = accounts;
    if (access == null || accountRepository == null) return [];
    final activeAccounts = accountRepository.all;
    final retained = {
      if (automatic && access is HostedCatalogEligibility)
        for (final account in activeAccounts)
          if (!(access as HostedCatalogEligibility).supportsHostedCatalog(
            account,
          ))
            account.id,
    };
    final repositories = <RemoteIdentity, CatalogRepository>{
      for (final repo in catalog)
        if (repo.accountIds.any(retained.contains))
          ?identifyRemote(repo.url): CatalogRepository(
            repo.name,
            repo.url,
            repo.accountIds.where(retained.contains).toList(),
            cloneUrls: {
              for (final id in repo.cloneUrls.keys.where(retained.contains))
                id: repo.cloneUrls[id]!,
            },
          ),
    };
    final verified = verifiedAccounts.intersection(retained);
    final warnings = <String>[];
    _catalogRetryAfter.removeWhere(
      (id, _) => activeAccounts.every((account) => account.id != id),
    );
    for (final account in activeAccounts) {
      if (_disposed) return warnings;
      if (retained.contains(account.id)) continue;
      if (!access.supports(account)) {
        warnings.add(
          '${account.label}: Hosted listing is unavailable for this provider or authentication method.',
        );
        continue;
      }
      final retryAfter = _catalogRetryAfter[account.id];
      if (retryAfter != null && retryAfter.isAfter(DateTime.now())) {
        warnings.add(
          '${account.label}: Provider rate limit cooldown is active.',
        );
        continue;
      }
      _catalogRetryAfter.remove(account.id);
      try {
        final result = await access.listRepositories(account);
        verified.add(account.id);
        for (final repo in result.repositories) {
          final key = identifyRemote(repo.url);
          if (key == null) continue;
          final existing = repositories[key];
          repositories[key] = CatalogRepository(
            existing?.name ?? repo.name,
            existing?.url.startsWith('https://') == true
                ? existing!.url
                : repo.url,
            {...?existing?.accountIds, ...repo.accountIds}.toList(),
            cloneUrls: {...?existing?.cloneUrls, account.id: repo.url},
          );
        }
        if (result.restricted) {
          warnings.add(
            account.provider == 'GitHub'
                ? '${account.label}: Some organization repositories require GitHub SSO authorization.'
                : '${account.label}: Some repositories were unavailable. Check permissions and clone addresses.',
          );
        }
      } on HostedAccountFailure catch (error) {
        if (error.retryAfter case final retry?) {
          _catalogRetryAfter[account.id] = retry;
        }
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
