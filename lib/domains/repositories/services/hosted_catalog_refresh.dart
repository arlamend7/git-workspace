import 'dart:async';

import '../../settings/app_settings.dart';
import '../../settings/settings_service.dart';
import '../../storage/services/workspace_store.dart';
import 'repositories.dart';

final class HostedCatalogRefresh {
  HostedCatalogRefresh(this.store, this.repositories);

  final WorkspaceStore store;
  final Repositories repositories;
  Timer? _timer;
  FetchInterval? _interval;
  var _running = false;
  var _disposed = false;

  void start() {
    store.addListener(_update);
    if (SettingsService(store).read(AppSettings.autoRefreshCatalog)) {
      unawaited(_refresh());
    } else {
      _update();
    }
  }

  void _update() {
    final settings = SettingsService(store);
    final interval = settings.read(AppSettings.catalogInterval);
    if (_disposed || !settings.read(AppSettings.autoRefreshCatalog)) {
      _timer?.cancel();
      _timer = null;
    } else if (!_running && (_timer == null || interval != _interval)) {
      _timer?.cancel();
      _timer = Timer(interval.duration, () => unawaited(_refresh()));
    }
    _interval = interval;
  }

  Future<void> _refresh() async {
    _timer = null;
    _running = true;
    try {
      await repositories.refreshHosted(automatic: true);
    } finally {
      _running = false;
      _update();
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    store.removeListener(_update);
  }
}
