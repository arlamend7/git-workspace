import 'dart:async';

import '../../settings/app_settings.dart';
import '../../settings/settings_service.dart';

import '../../storage/services/workspace_store.dart';
import '../contracts/synchronize_operations.dart';
import '../models/checkout.dart';
import 'repositories.dart';

class BackgroundFetch {
  BackgroundFetch(
    this.store,
    this.repositories,
    this.operations, {
    this.onFailure,
  });

  final WorkspaceStore store;
  final Repositories repositories;
  final SynchronizeOperations operations;
  final Future<void> Function()? onFailure;
  Timer? _timer;
  bool _running = false;
  bool _retried = false;
  FetchInterval _interval = FetchInterval.fifteenMinutes;
  bool _disposed = false;
  bool _waitingForLocal = false;

  static bool eligible(Checkout checkout) =>
      checkout.remotes.any((remote) => remote.url.isNotEmpty);

  bool get _enabled =>
      !_disposed && SettingsService(store).read(AppSettings.backgroundFetch);

  void start({Future<void>? localReady}) {
    store.addListener(_update);
    if (localReady != null) {
      _waitingForLocal = true;
      final startupFetch =
          _enabled && SettingsService(store).read(AppSettings.fetchOnStartup);
      unawaited(_startAfterLocal(localReady, startupFetch));
    }
    _update();
  }

  Future<void> _startAfterLocal(
    Future<void> localReady,
    bool startupFetch,
  ) async {
    try {
      await localReady;
    } catch (_) {
      startupFetch = false;
    }
    _waitingForLocal = false;
    if (_enabled &&
        startupFetch &&
        SettingsService(store).read(AppSettings.fetchOnStartup)) {
      _schedule(Duration.zero);
    } else {
      _update();
    }
  }

  void _update() {
    final interval = SettingsService(store).read(AppSettings.fetchInterval);
    final changed = interval != _interval;
    _interval = interval;
    if (!_enabled) {
      _timer?.cancel();
      _timer = null;
      _retried = false;
    } else if (!_waitingForLocal && !_running && (_timer == null || changed)) {
      _schedule(_interval.duration);
    }
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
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
        if (!eligible(checkout)) continue;
        final settings = SettingsService(store);
        if (settings.read(AppSettings.fetchSelectedOnly) &&
            !settings
                .read(AppSettings.fetchRepositoryPaths)
                .contains(checkout.path)) {
          continue;
        }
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
      final retrySoon = failed && !_retried;
      if (retrySoon &&
          _enabled &&
          SettingsService(store).read(AppSettings.notificationsEnabled)) {
        unawaited(_notifyFailure());
      }
      _retried = failed;
      _schedule(retrySoon ? const Duration(minutes: 5) : _interval.duration);
    }
  }

  Future<void> _notifyFailure() async {
    try {
      await onFailure?.call();
    } catch (_) {
      // Notification delivery is independent of Git scheduling.
    }
  }

  void dispose() {
    _disposed = true;
    store.removeListener(_update);
    _timer?.cancel();
  }
}
