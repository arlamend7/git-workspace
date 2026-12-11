import 'package:flutter/foundation.dart';

typedef LatestWorkspaceRelease = Future<String?> Function();

final class ReleaseChecks extends ChangeNotifier {
  ReleaseChecks(this._latestRelease);

  final LatestWorkspaceRelease _latestRelease;
  DateTime? lastChecked;
  String? latest;
  bool failed = false;
  Future<void>? _pending;
  bool _disposed = false;

  bool get checking => _pending != null;

  Future<void> check() {
    if (_disposed) return Future.value();
    if (_pending case final active?) return active;
    final pending = _pending = Future<void>.microtask(_check);
    notifyListeners();
    return pending;
  }

  Future<void> _check() async {
    try {
      latest = await _latestRelease();
      failed = false;
    } catch (_) {
      failed = true;
    } finally {
      lastChecked = DateTime.now();
      _pending = null;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
