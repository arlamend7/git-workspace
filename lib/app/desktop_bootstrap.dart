import 'package:file_selector/file_selector.dart';

import '../data/accounts/github/github_account_access.dart';
import '../data/git/git_cli.dart';
import '../data/integrations/desktop_repository_launcher.dart';
import '../data/repositories/git/local_branch_operations.dart';
import '../data/repositories/git/local_clone.dart';
import '../data/repositories/git/local_discovery.dart';
import '../data/repositories/git/local_synchronize.dart';
import '../data/storage/file_workspace_storage.dart';
import 'workspace_app.dart';

WorkspaceApp buildDesktopApp() {
  const git = GitCli();
  const discovery = LocalDiscovery(git);
  return WorkspaceApp(
    storage: FileWorkspaceStorage.forDesktop(),
    hostedAccountAccess: const GitHubAccountAccess(git),
    readGlobalGitIdentity: git.readGlobalIdentity,
    chooseDirectory: getDirectoryPath,
    clone: const LocalClone(git).call,
    discovery: discovery,
    validateCheckout: discovery.validateCheckout,
    launchRepository: launchRepository,
    synchronize: const LocalSynchronize(git),
    branches: const LocalBranchOperations(git),
  );
}
