import 'dart:io';

import '../data/startup/macos_login_startup.dart';
import '../data/startup/linux_login_startup.dart';
import '../data/startup/windows_login_startup.dart';
import '../data/storage/desktop_preferences_files.dart';
import '../domains/settings/app_settings.dart';
import '../domains/repositories/contracts/repository_launcher.dart';
import '../domains/settings/settings_service.dart';

import 'package:file_selector/file_selector.dart';

import '../data/accounts/desktop_account_access.dart';
import '../data/accounts/workspace_account_repository.dart';
import '../data/git/git_cli.dart';
import '../data/git/github_credential_arguments.dart';
import '../data/integrations/desktop_repository_launcher.dart';
import '../data/integrations/desktop_setup_tools.dart';
import '../data/integrations/desktop_workspace_release.dart';
import '../data/repositories/git/local_branch_operations.dart';
import '../data/repositories/git/local_clone.dart';
import '../data/repositories/git/local_discovery.dart';
import '../data/repositories/git/local_synchronize.dart';
import '../data/storage/file_workspace_storage.dart';
import '../domains/storage/services/workspace_store.dart';
import 'workspace_app.dart';

WorkspaceApp buildDesktopApp() {
  final store = WorkspaceStore(FileWorkspaceStorage.forDesktop());
  final settings = SettingsService(store);
  final git = GitCli(
    resolveExecutable: () => settings.read(AppSettings.gitExecutable) ?? 'git',
  );
  final discovery = LocalDiscovery(
    git,
    deepScan: () => settings.read(AppSettings.deepDiscovery),
    skipCommonDirectories: () => settings.read(AppSettings.skipCommonFolders),
  );
  final credentials = GitHubCredentialArguments(
    WorkspaceAccountRepository(store),
    allowSystemCredentials: () =>
        settings.read(AppSettings.allowSystemCredentials),
  );
  return WorkspaceApp(
    store: store,
    setupTools: DesktopSetupTools(git),
    nativeDesktopCommands: true,
    hostedAccountAccess: DesktopAccountAccess(git),
    chooseDirectory: getDirectoryPath,
    latestRelease: latestStableWorkspaceRelease,
    checkGitExecutable: GitCli.checkExecutable,
    openSupportLink: openWorkspaceSupportLink,
    clone: LocalClone(git, credentialArguments: credentials.forUrl).call,
    discovery: discovery,
    validateCheckout: discovery.validateCheckout,
    scanCheckoutFolders: discovery.scanCheckoutFolders,
    launchRepository: (path, target) => launchRepository(
      path,
      target,
      preferredApp: switch (target) {
        RepositoryTarget.terminal => settings.read(AppSettings.terminalApp),
        RepositoryTarget.editor => settings.read(AppSettings.editorApp),
        RepositoryTarget.folder => null,
      },
    ),
    installedRepositoryApps: installedRepositoryApps,
    preferencesFiles: const DesktopPreferencesFiles(),
    loginStartup: switch (Platform.operatingSystem) {
      'macos' => const MacLoginStartup(),
      'windows' => WindowsLoginStartup(Platform.resolvedExecutable),
      'linux' => LinuxLoginStartup.forEnvironment(
        Platform.environment,
        Platform.resolvedExecutable,
      ),
      _ => null,
    },
    synchronize: LocalSynchronize(
      git,
      credentialArguments: credentials.forRemote,
    ),
    branches: LocalBranchOperations(git),
  );
}
