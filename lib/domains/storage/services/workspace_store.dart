import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../contracts/workspace_storage.dart';

class WorkspaceStore extends ChangeNotifier {
  WorkspaceStore(this.storage);

  final WorkspaceStorage storage;
  Map<String, dynamic> _data = {'version': 1};
  Future<void> _pending = Future.value();
  bool _disposed = false;

  T? get<T>(String key) => _copy(_data[key]) as T?;

  Future<void> load() async {
    final raw = await storage.read();
    if (raw == null || _disposed) return;
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
      throw const FormatException('Unsupported workspace file format.');
    }
    _data = decoded;
    notifyListeners();
  }

  Future<void> change(FutureOr<void> Function(Map<String, dynamic>) update) {
    final operation = _pending.then((_) async {
      final next = _copy(_data) as Map<String, dynamic>;
      await update(next);
      final encoded = jsonEncode(next);
      await storage.write(encoded);
      _data = jsonDecode(encoded) as Map<String, dynamic>;
      if (!_disposed) notifyListeners();
    });
    _pending = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  static dynamic _copy(dynamic value) => jsonDecode(jsonEncode(value));
}
