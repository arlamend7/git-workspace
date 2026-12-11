import '../../settings/app_settings.dart';
import '../../settings/settings_service.dart';

import 'dart:async';

import '../../storage/services/workspace_store.dart';
import '../contracts/synchronize_operations.dart';
import 'repositories.dart';

class BackgroundFetch {
  BackgroundFetch(this.store, this.repositories, this.operations);

  final WorkspaceStore store;
  final Repositories repositories;
  final SynchronizeOperations operations;
  Timer? _timer;
  bool _running = false;
  bool _disposed = false;

  bool get _enabled =>
      !_disposed && SettingsService(store).read(AppSettings.backgroundFetch);

  void start() {
    store.addListener(_update);
    _update();
  }

  void _update() {
    if (!_enabled) {
      _timer?.cancel();
      _timer = null;
    } else if (!_running && _timer == null) {
      _schedule(const Duration(minutes: 15));
    }
  }

  void _schedule(Duration delay) {
    if (_enabled) _timer = Timer(delay, () => unawaited(_fetch()));
  }

  Future<void> _fetch() async {
    _timer = null;
    if (!_enabled) return;
    _running = true;
    var failed = false;
    final attempted = <String>[];
    try {
      for (final checkout in List.of(repositories.checkouts)) {
        if (!_enabled) break;
        if (!checkout.remotes.any((remote) => remote.url.isNotEmpty)) continue;
        attempted.add(checkout.path);
        try {
          final outcomes = await operations.fetch(checkout);
          failed = outcomes.any((outcome) => outcome.error != null) || failed;
        } catch (_) {
          failed = true;
        }
      }
      if (attempted.isNotEmpty && _enabled) {
        await repositories.refreshAfterGitOperation(paths: attempted);
      }
    } catch (_) {
      failed = true;
    } finally {
      _running = false;
      _schedule(Duration(minutes: failed ? 5 : 15));
    }
  }

  void dispose() {
    _disposed = true;
    store.removeListener(_update);
    _timer?.cancel();
  }
}
