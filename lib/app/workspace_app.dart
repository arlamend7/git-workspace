import 'package:material_ui/material_ui.dart';

import '../data/repositories/memory_discovery.dart';
import '../domains/accounts/contracts/hosted_account_access.dart';
import '../domains/accounts/models/git_identity.dart';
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
import 'workspace_app_state.dart';

class WorkspaceApp extends StatefulWidget {
  const WorkspaceApp({
    this.storage,
    this.store,
    this.readGlobalGitIdentity,
    this.hostedAccountAccess,
    this.clone,
    this.chooseDirectory,
    this.latestRelease,
    this.checkGitExecutable,
    this.openSupportLink,
    this.validateCheckout,
    this.scanCheckoutFolders,
    this.launchRepository,
    this.synchronize,
    this.branches,
    this.discovery = const MemoryDiscovery(),
    this.demo = false,
    this.nativeDesktopCommands = false,
    super.key,
  });

  final WorkspaceStorage? storage;
  final WorkspaceStore? store;
  final Future<GitIdentity?> Function()? readGlobalGitIdentity;
  final HostedAccountAccess? hostedAccountAccess;
  final CloneRepository? clone;
  final ChooseDirectory? chooseDirectory;
  final LatestWorkspaceRelease? latestRelease;
  final CheckGitExecutable? checkGitExecutable;
  final OpenSupportLink? openSupportLink;
  final ValidateCheckout? validateCheckout;
  final ScanCheckoutFolders? scanCheckoutFolders;
  final RepositoryLauncher? launchRepository;
  final SynchronizeOperations? synchronize;
  final BranchOperations? branches;
  final RepositoryDiscovery discovery;
  final bool demo;
  final bool nativeDesktopCommands;

  @override
  State<WorkspaceApp> createState() => WorkspaceAppState();
}
