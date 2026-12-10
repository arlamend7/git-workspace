import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import 'app/workspace_app.dart';
import 'platform/git/git_cli.dart';
import 'platform/git/local_branch_operations.dart';
import 'platform/git/local_discovery.dart';
import 'platform/git/local_clone.dart';
import 'platform/git/local_synchronize.dart';
import 'platform/storage/file_workspace_storage.dart';

void main() => runApp(
  WorkspaceApp(
    storage: FileWorkspaceStorage.forDesktop(),
    chooseDirectory: getDirectoryPath,
    clone: const LocalClone(GitCli()).call,
    discovery: const LocalDiscovery(GitCli()),
    synchronize: const LocalSynchronize(GitCli()),
    branches: const LocalBranchOperations(GitCli()),
  ),
);
