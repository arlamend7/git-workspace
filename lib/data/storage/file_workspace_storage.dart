import 'dart:io';

import '../../domains/storage/contracts/workspace_storage.dart';
import '../../domains/settings/portable_preferences.dart';
import '../../domains/settings/preferences_files.dart';

class FileWorkspaceStorage
    implements LocalWorkspaceStorage, PreferencesBackups {
  FileWorkspaceStorage(this.file);

  factory FileWorkspaceStorage.forDesktop() {
    final environment = Platform.environment;
    final home = environment['HOME'] ?? environment['USERPROFILE'];
    final root = switch (Platform.operatingSystem) {
      'windows' => environment['LOCALAPPDATA'] ?? home,
      'macos' => home == null ? null : '$home/Library/Application Support',
      _ =>
        environment['XDG_DATA_HOME'] ??
            (home == null ? null : '$home/.local/share'),
    };
    if (root == null) {
      throw StateError('The system app data folder is unavailable.');
    }
    return FileWorkspaceStorage(File('$root/GitWorkspace/workspace.json'));
  }

  final File file;

  @override
  String get workspaceDirectory => file.parent.absolute.path;

  @override
  Future<String?> read() async =>
      await file.exists() ? file.readAsString() : null;

  @override
  Future<void> write(String data) => _atomicWrite(file, data);

  Directory get _backups =>
      Directory('${file.parent.path}/preferences-backups');

  Future<List<File>> _listBackups() async {
    if (!await _backups.exists()) return [];
    return [
      await for (final entry in _backups.list(followLinks: false))
        if (entry is File &&
            RegExp(r'/preferences-\d{16,}\.json$')
                .hasMatch(entry.path.replaceAll('\\', '/')))
          entry,
    ]..sort((a, b) => b.path.compareTo(a.path));
  }

  @override
  Future<void> backupPreferences(String contents) async {
    // The archive parser rejects fields outside the portable preference format.
    PortablePreferences.parse(contents);
    final created = DateTime.now().microsecondsSinceEpoch;
    await _atomicWrite(
      File('${_backups.path}/preferences-$created.json'),
      contents,
    );
    for (final expired in (await _listBackups()).skip(5)) {
      await expired.delete();
    }
  }

  @override
  Future<String?> latestPreferencesBackup() async {
    for (final backup in await _listBackups()) {
      if (await backup.length() > PortablePreferences.maxBytes) continue;
      try {
        final contents = await backup.readAsString();
        PortablePreferences.parse(contents);
        return contents;
      } on FormatException {
        continue;
      }
    }
    return null;
  }

  Future<void> _atomicWrite(File destination, String data) async {
    await destination.parent.create(recursive: true);
    final staging = await destination.parent.createTemp('.workspace-');
    try {
      final next = File('${staging.path}/state.json');
      await next.writeAsString(data, flush: true);
      await next.rename(destination.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }
}
