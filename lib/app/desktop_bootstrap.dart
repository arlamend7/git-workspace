import '../data/integrations/desktop_workspace_notifications.dart';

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
  final accounts = WorkspaceAccountRepository(store);
  final credentials = GitHubCredentialArguments(
    accounts,
    allowSystemCredentials: () =>
        settings.read(AppSettings.allowSystemCredentials),
  );
  return WorkspaceApp(
    store: store,
    setupTools: DesktopSetupTools(git),
    nativeDesktopCommands: true,
    hostedAccountAccess: DesktopAccountAccess(
      git,
      refreshMemberships: accounts.refreshAzureMemberships,
    ),
    chooseDirectory: getDirectoryPath,
    chooseCloneDirectory: _chooseCloneDirectory,
    notifications: const DesktopWorkspaceNotifications(),
    chooseKeyFile: _chooseKeyFile,
    latestRelease: latestStableWorkspaceRelease,
    checkGitExecutable: GitCli.checkExecutable,
    openSupportLink: openWorkspaceSupportLink,
    clone: LocalClone(git, credentialArguments: credentials.forUrl).call,
    discovery: discovery,
    validateCheckout: discovery.validateCheckout,
    scanCheckoutFolders: discovery.scanRepositories,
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
      confirmCleanPull: () =>
          !settings.read(AppSettings.fastForwardPullWhenClean),
      credentialArguments: credentials.forRemote,
    ),
    branches: LocalBranchOperations(git),
  );
}

Future<String?> _chooseKeyFile() async {
  final home =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  final ssh = home == null ? null : '$home${Platform.pathSeparator}.ssh';
  final file = await openFile(
    initialDirectory: ssh != null && Directory(ssh).existsSync() ? ssh : null,
    confirmButtonText: 'Use key',
  );
  return file?.path;
}

Future<String?> _chooseCloneDirectory(String? configured) async {
  var path = configured;
  final home =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  if (path != null &&
      (path.startsWith('~/') ||
          (Platform.isWindows && path.startsWith('~\\'))) &&
      home != null) {
    path = '$home${Platform.pathSeparator}${path.substring(2)}';
  }
  final folder = path == null ? null : Directory(path);
  return getDirectoryPath(
    initialDirectory:
        folder != null && folder.isAbsolute && await folder.exists()
        ? folder.path
        : null,
  );
}
