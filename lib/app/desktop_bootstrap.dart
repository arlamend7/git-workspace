import 'package:file_selector/file_selector.dart';

import 'workspace_app.dart';
import '../platform/git/git_cli.dart';
import '../platform/git/local_branch_operations.dart';
import '../platform/git/local_discovery.dart';
import '../platform/git/local_clone.dart';
import '../platform/git/local_synchronize.dart';
import '../platform/storage/file_workspace_storage.dart';

WorkspaceApp buildDesktopApp() {
  const git = GitCli();
  return WorkspaceApp(
    storage: FileWorkspaceStorage.forDesktop(),
    chooseDirectory: getDirectoryPath,
    clone: const LocalClone(git).call,
    discovery: const LocalDiscovery(git),
    synchronize: const LocalSynchronize(git),
    branches: const LocalBranchOperations(git),
  );
}
