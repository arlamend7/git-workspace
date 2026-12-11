import 'dart:convert';

import 'app_settings.dart';
import 'settings_service.dart';

final class PortablePreferences {
  PortablePreferences._(this._values);

  static const _format = 'git-workspace-preferences';
  static const maxBytes = 16 * 1024;
  static const _fields = <_PortableField<Object?>>[
    _PortableField<AppAppearance>(AppSettings.appearance, 'Appearance'),
    _PortableField<InterfaceDensity>(
      AppSettings.interfaceDensity,
      'Interface density',
    ),
    _PortableField<bool>(
      AppSettings.scanOnStartup,
      'Scan monitored folders on startup',
    ),
    _PortableField<bool>(AppSettings.recursive, 'Scan recursively'),
    _PortableField<bool>(
      AppSettings.deepDiscovery,
      'Search inside Git repositories',
    ),
    _PortableField<bool>(
      AppSettings.skipCommonFolders,
      'Skip build and dependency folders',
    ),
    _PortableField<FetchInterval>(
      AppSettings.fetchInterval,
      'Background fetch interval',
    ),
  ];

  final Map<_PortableField<Object?>, Object?> _values;

  static String export(SettingsService settings) =>
      _encode({for (final field in _fields) field.key: field.export(settings)});

  static String _encode(Map<String, Object?> preferences) =>
      const JsonEncoder.withIndent(
        '  ',
      ).convert({'format': _format, 'version': 1, 'preferences': preferences});

  static String _snapshot(SettingsDraft draft) =>
      _encode({for (final field in _fields) field.key: field.capture(draft)});

  static Future<bool> reset(
    SettingsService settings, {
    required Future<void> Function(String) backup,
  }) => PortablePreferences._({
    for (final field in _fields) field: field.defaultValue,
  }).apply(settings, backup: backup);

  factory PortablePreferences.parse(String source) {
    if (source.length > maxBytes || utf8.encode(source).length > maxBytes) {
      throw const FormatException('The settings file is too large.');
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != _format ||
        decoded['version'] is! int ||
        decoded['version'] != 1 ||
        decoded['preferences'] is! Map<String, dynamic>) {
      throw const FormatException(
        'Choose a compatible Git Workspace preferences file.',
      );
    }
    final values = decoded['preferences'] as Map<String, dynamic>;
    final result = <_PortableField<Object?>, Object?>{};
    for (final field in _fields) {
      if (values.containsKey(field.key)) {
        result[field] = field.decode(values[field.key]);
      }
    }
    if (result.isEmpty || result.length != values.length) {
      throw const FormatException('The file contains unsupported preferences.');
    }
    return PortablePreferences._(result);
  }

  Iterable<({String label, String value})> get preview sync* {
    for (final entry in _values.entries) {
      yield (
        label: entry.key.label,
        value: switch (entry.value) {
          final AppAppearance appearance => appearance.name,
          final InterfaceDensity density => density.name,
          final FetchInterval interval => '${interval.minutes} minutes',
          true => 'On',
          false => 'Off',
          _ => throw StateError('Unsupported preference value.'),
        },
      );
    }
  }

  Future<bool> apply(
    SettingsService settings, {
    Future<void> Function(String)? backup,
  }) async {
    var discoveryChanged = false;
    await settings.edit((draft) async {
      if (!_values.entries.any(
        (entry) => entry.key.changed(draft, entry.value),
      )) {
        return;
      }
      if (backup != null) await backup(_snapshot(draft));
      for (final entry in _values.entries) {
        if (entry.key.affectsDiscovery &&
            entry.key.changed(draft, entry.value)) {
          discoveryChanged = true;
        }
        entry.key.apply(draft, entry.value);
      }
    });
    return discoveryChanged;
  }
}

final class _PortableField<T> {
  const _PortableField(this._setting, this.label);

  final Setting<T> _setting;
  final String label;

  String get key => _setting.key;
  bool get affectsDiscovery =>
      _setting == AppSettings.recursive ||
      _setting == AppSettings.deepDiscovery ||
      _setting == AppSettings.skipCommonFolders;

  bool changed(SettingsDraft draft, Object? value) =>
      draft.read(_setting) != value;

  T get defaultValue => _setting.decode(null);

  Object? export(SettingsService settings) =>
      _setting.encode(settings.read(_setting));

  Object? capture(SettingsDraft draft) => _setting.encode(draft.read(_setting));

  Object? decode(Object? raw) {
    final decoded = _setting.decode(raw);
    final encoded = _setting.encode(decoded);
    if (encoded != raw || encoded.runtimeType != raw.runtimeType) {
      throw FormatException('Invalid value for $label.');
    }
    return decoded;
  }

  void apply(SettingsDraft draft, Object? value) =>
      draft.write(_setting, value as T);
}
