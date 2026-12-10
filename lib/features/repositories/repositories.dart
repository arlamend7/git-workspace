import 'package:flutter/foundation.dart';

import '../../platform/storage/workspace_store.dart';

class GitRemote {
  const GitRemote(this.name, this.url);
  final String name;
  final String url;
}

class Checkout {
  const Checkout({
    required this.path,
    required this.name,
    required this.branch,
    required this.changedFiles,
    this.ahead,
    this.behind,
    this.upstream,
    this.upstreamRemote,
    this.remotes = const [],
  });

  final String path;
  final String name;
  final String? branch;
  final int changedFiles;
  final int? ahead;
  final int? behind;
  final String? upstream;
  final String? upstreamRemote;
  final List<GitRemote> remotes;
}

class CatalogRepository {
  const CatalogRepository(this.name, this.url, this.accountIds);
  final String name;
  final String url;
  final List<String> accountIds;
}

class DiscoveryResult {
  const DiscoveryResult(this.checkouts, {this.warnings = const []});
  final List<Checkout> checkouts;
  final List<String> warnings;
}

abstract interface class RepositoryDiscovery {
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  });
}

class MemoryDiscovery implements RepositoryDiscovery {
  const MemoryDiscovery([this.examples = const []]);
  final List<Checkout> examples;

  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) async => DiscoveryResult(examples);
}

class Repositories extends ChangeNotifier {
  Repositories(this.store, this.discovery);
  final WorkspaceStore store;
  final RepositoryDiscovery discovery;

  List<String> get roots =>
      (store.get<List<dynamic>>('roots') ?? []).cast<String>();
  Future<void> register(Checkout repo) async {
    try {
      await store.change((data) {
        final paths = (data['registeredCheckouts'] as List<dynamic>?) ?? [];
        data['registeredCheckouts'] = {...paths, repo.path}.toList();
      });
    } catch (_) {
      throw StateError(
        'Clone finished at ${repo.path}. Add it as a monitored folder and refresh to register it.',
      );
    }
    checkouts = [...checkouts.where((item) => item.path != repo.path), repo];
    if (!_disposed) notifyListeners();
  }

  List<Checkout> checkouts = [];
  List<CatalogRepository> catalog = [];
  List<String> warnings = [];
  bool refreshing = false;
  bool _disposed = false;

  Future<void> refresh() async {
    if (refreshing) return;
    refreshing = true;
    notifyListeners();
    try {
      final result = await discovery.discover(
        [
          ...roots,
          ...(store.get<List<dynamic>>('registeredCheckouts') ?? [])
              .cast<String>(),
        ],
        recursive: store.get<bool>('recursive') ?? true,
        excludes: (store.get<List<dynamic>>('excludes') ?? []).cast<String>(),
      );
      checkouts = result.checkouts;
      warnings = result.warnings;
    } catch (_) {
      warnings = [
        'Could not refresh local repositories. Check Git and your monitored folders.',
      ];
    } finally {
      refreshing = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
