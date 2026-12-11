import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

import '../../domains/settings/portable_preferences.dart';
import '../../domains/settings/preferences_files.dart';

final class DesktopPreferencesFiles implements PreferencesFiles {
  const DesktopPreferencesFiles();

  static const _json = XTypeGroup(
    label: 'JSON preferences',
    extensions: ['json'],
    uniformTypeIdentifiers: ['public.json'],
    mimeTypes: ['application/json'],
  );

  @override
  Future<String?> open() async {
    final selection = await openFile(acceptedTypeGroups: [_json]);
    if (selection == null) return null;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in selection.openRead(
      0,
      PortablePreferences.maxBytes + 1,
    )) {
      bytes.add(chunk);
      if (bytes.length > PortablePreferences.maxBytes) {
        throw const FormatException('The settings file is too large.');
      }
    }
    return utf8.decode(bytes.takeBytes());
  }

  @override
  Future<bool> save(String contents) async {
    final destination = await getSaveLocation(
      suggestedName: 'git-workspace-preferences.json',
      acceptedTypeGroups: [_json],
      confirmButtonText: 'Export',
    );
    if (destination == null) return false;
    await XFile.fromData(
      utf8.encode(contents),
      mimeType: 'application/json',
    ).saveTo(destination.path);
    return true;
  }
}
