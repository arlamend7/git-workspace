import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import 'app/workspace_app.dart';
import 'platform/git/git_cli.dart';
import 'platform/git/local_discovery.dart';
import 'platform/storage/file_workspace_storage.dart';

void main() => runApp(
  WorkspaceApp(
    storage: FileWorkspaceStorage.forDesktop(),
    chooseDirectory: getDirectoryPath,
    discovery: const LocalDiscovery(GitCli()),
  ),
);
