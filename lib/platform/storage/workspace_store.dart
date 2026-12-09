import 'dart:convert';

import 'package:flutter/foundation.dart';

abstract interface class WorkspaceStorage {
  Future<String?> read();
  Future<void> write(String data);
}

class MemoryWorkspaceStorage implements WorkspaceStorage {
  String? _data;

  @override
  Future<String?> read() async => _data;

  @override
  Future<void> write(String data) async => _data = data;
}

class WorkspaceStore extends ChangeNotifier {
  WorkspaceStore(this.storage);

  final WorkspaceStorage storage;
  Map<String, dynamic> _data = {'version': 1};
  Future<void> _pending = Future.value();

  T? get<T>(String key) => _copy(_data[key]) as T?;

  Future<void> load() async {
    final raw = await storage.read();
    if (raw == null) return;
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
      throw const FormatException('Unsupported workspace file format.');
    }
    _data = decoded;
    notifyListeners();
  }

  Future<void> change(void Function(Map<String, dynamic>) update) {
    final operation = _pending.then((_) async {
      final next = _copy(_data) as Map<String, dynamic>;
      update(next);
      final encoded = jsonEncode(next);
      await storage.write(encoded);
      _data = jsonDecode(encoded) as Map<String, dynamic>;
      notifyListeners();
    });
    _pending = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  static dynamic _copy(dynamic value) => jsonDecode(jsonEncode(value));
}
