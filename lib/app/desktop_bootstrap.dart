import 'package:file_selector/file_selector.dart';

import '../data/accounts/github/github_account_access.dart';
import '../data/accounts/workspace_account_repository.dart';
import '../data/git/git_cli.dart';
import '../data/git/github_credential_arguments.dart';
import '../data/integrations/desktop_repository_launcher.dart';
import '../data/integrations/desktop_workspace_release.dart';
import '../data/repositories/git/local_branch_operations.dart';
import '../data/repositories/git/local_clone.dart';
import '../data/repositories/git/local_discovery.dart';
import '../data/repositories/git/local_synchronize.dart';
import '../data/storage/file_workspace_storage.dart';
import '../domains/storage/services/workspace_store.dart';
import 'workspace_app.dart';

WorkspaceApp buildDesktopApp() {
  const git = GitCli();
  const discovery = LocalDiscovery(git);
  final store = WorkspaceStore(FileWorkspaceStorage.forDesktop());
  final credentials = GitHubCredentialArguments(
    WorkspaceAccountRepository(store),
  );
  return WorkspaceApp(
    store: store,
    nativeDesktopCommands: true,
    hostedAccountAccess: const GitHubAccountAccess(git),
    readGlobalGitIdentity: git.readGlobalIdentity,
    chooseDirectory: getDirectoryPath,
    latestRelease: latestStableWorkspaceRelease,
    openSupportLink: openWorkspaceSupportLink,
    clone: LocalClone(git, credentialArguments: credentials.forUrl).call,
    discovery: discovery,
    validateCheckout: discovery.validateCheckout,
    launchRepository: launchRepository,
    synchronize: LocalSynchronize(
      git,
      credentialArguments: credentials.forRemote,
    ),
    branches: const LocalBranchOperations(git),
  );
}
