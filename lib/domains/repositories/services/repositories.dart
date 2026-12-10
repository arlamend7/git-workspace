import 'package:flutter/foundation.dart';

import '../../storage/services/workspace_store.dart';
import '../contracts/repository_discovery.dart';
import '../models/catalog_repository.dart';
import '../models/checkout.dart';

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
  Future<void>? _activeRefresh;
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
      _activeRefresh = null;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
