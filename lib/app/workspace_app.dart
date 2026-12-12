import '../domains/settings/workspace_notifications.dart';
import '../domains/settings/login_startup.dart';
import '../domains/settings/preferences_files.dart';

import 'package:material_ui/material_ui.dart';

import '../data/repositories/memory_discovery.dart';
import '../domains/accounts/contracts/hosted_account_access.dart';
import '../domains/repositories/contracts/branch_operations.dart';
import '../domains/repositories/contracts/clone_repository.dart';
import '../domains/repositories/contracts/repository_discovery.dart';
import '../domains/repositories/contracts/repository_launcher.dart';
import '../domains/repositories/contracts/synchronize_operations.dart';
import '../domains/storage/contracts/workspace_storage.dart';
import '../domains/storage/services/workspace_store.dart';
import '../features/settings/about_section.dart';
import '../features/settings/folders_section.dart';
import '../features/settings/git_executable_setting.dart';
import '../features/setup/setup_tools.dart';
import 'workspace_app_state.dart';

class WorkspaceApp extends StatefulWidget {
  const WorkspaceApp({
    this.storage,
    this.store,
    this.hostedAccountAccess,
    this.clone,
    this.chooseDirectory,
    this.chooseKeyFile,
    this.latestRelease,
    this.checkGitExecutable,
    this.setupTools,
    this.openSupportLink,
    this.validateCheckout,
    this.scanCheckoutFolders,
    this.launchRepository,
    this.installedRepositoryApps,
    this.preferencesFiles,
    this.loginStartup,
    this.notifications,
    this.chooseCloneDirectory,
    this.synchronize,
    this.branches,
    this.discovery = const MemoryDiscovery(),
    this.demo = false,
    this.nativeDesktopCommands = false,
    super.key,
  });

  final WorkspaceStorage? storage;
  final WorkspaceStore? store;
  final HostedAccountAccess? hostedAccountAccess;
  final CloneRepository? clone;
  final ChooseDirectory? chooseDirectory;
  final ChooseFile? chooseKeyFile;
  final LatestWorkspaceRelease? latestRelease;
  final CheckGitExecutable? checkGitExecutable;
  final SetupTools? setupTools;
  final OpenSupportLink? openSupportLink;
  final ValidateCheckout? validateCheckout;
  final ScanCheckoutFolders? scanCheckoutFolders;
  final RepositoryLauncher? launchRepository;
  final InstalledRepositoryApps? installedRepositoryApps;
  final PreferencesFiles? preferencesFiles;
  final LoginStartup? loginStartup;
  final WorkspaceNotifications? notifications;
  final Future<String?> Function(String?)? chooseCloneDirectory;
  final SynchronizeOperations? synchronize;
  final BranchOperations? branches;
  final RepositoryDiscovery discovery;
  final bool demo;
  final bool nativeDesktopCommands;

  @override
  State<WorkspaceApp> createState() => WorkspaceAppState();
}
