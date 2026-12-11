import 'dart:io';

import '../../domains/storage/contracts/workspace_storage.dart';

class FileWorkspaceStorage implements LocalWorkspaceStorage {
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
  Future<void> write(String data) async {
    await file.parent.create(recursive: true);
    final staging = await file.parent.createTemp('.workspace-');
    try {
      final next = File('${staging.path}/state.json');
      await next.writeAsString(data, flush: true);
      await next.rename(file.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }
}
