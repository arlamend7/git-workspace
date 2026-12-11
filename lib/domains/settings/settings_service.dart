import 'dart:async';

import '../storage/services/workspace_store.dart';
import 'app_settings.dart';

/// Typed preferences over the workspace's existing serialized writes.
final class SettingsService {
  const SettingsService(this._store);

  final WorkspaceStore _store;

  T read<T>(Setting<T> setting) =>
      setting.decode(_store.get<Object?>(setting.key));

  Future<void> write<T>(Setting<T> setting, T value) =>
      edit((draft) => draft.write(setting, value));

  Future<void> edit(FutureOr<void> Function(SettingsDraft) change) =>
      _store.change((data) => change(SettingsDraft._(data)));
}

final class SettingsDraft {
  SettingsDraft._(this._data);

  final Map<String, dynamic> _data;

  T read<T>(Setting<T> setting) => setting.decode(_data[setting.key]);

  void write<T>(Setting<T> setting, T value) {
    final encoded = setting.encode(value);
    if (encoded == null) {
      _data.remove(setting.key);
    } else {
      _data[setting.key] = encoded;
    }
  }
}
