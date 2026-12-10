import 'dart:async';

import '../domains/accounts/contracts/hosted_account_access.dart';
import '../data/accounts/workspace_account_repository.dart';
import '../data/storage/memory_workspace_storage.dart';
import '../domains/accounts/contracts/account_repository.dart';
import '../domains/accounts/models/git_identity.dart';
import '../domains/repositories/contracts/branch_operations.dart';
import '../domains/repositories/contracts/clone_repository.dart';
import '../domains/repositories/contracts/repository_discovery.dart';
import '../domains/repositories/contracts/repository_launcher.dart';
import '../domains/repositories/contracts/synchronize_operations.dart';
import '../domains/repositories/services/background_fetch.dart';
import '../domains/repositories/services/repositories.dart';
import '../domains/storage/contracts/workspace_storage.dart';
import '../domains/storage/services/workspace_store.dart';
import '../features/settings/about_section.dart';
import '../features/settings/folders_section.dart';
import '../features/settings/git_executable_setting.dart';

/// Owns the application services and the adapters supplied to each entry point.
final class WorkspaceDependencies {
  WorkspaceDependencies({
    WorkspaceStorage? storage,
    WorkspaceStore? workspaceStore,
    required RepositoryDiscovery discovery,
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
    this.backgroundFetchAvailable = true,
  }) : store =
           workspaceStore ??
           WorkspaceStore(storage ?? MemoryWorkspaceStorage()) {
    accounts = WorkspaceAccountRepository(store);
    repositories = Repositories(
      store,
      discovery,
      accounts: accounts,
      hostedAccess: hostedAccountAccess,
      validateCheckout: validateCheckout,
    );
  }

  final WorkspaceStore store;
  BackgroundFetch? _backgroundFetch;
  late final AccountRepository accounts;
  late final Repositories repositories;
  final Future<GitIdentity?> Function()? readGlobalGitIdentity;
  final HostedAccountAccess? hostedAccountAccess;
  GitIdentity? globalGitIdentity;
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
  final bool backgroundFetchAvailable;

  Future<void> initialize() async {
    await store.load();
    if (readGlobalGitIdentity case final read?) {
      globalGitIdentity = await read();
    }
    unawaited(repositories.refresh());
    if (synchronize case final operations? when backgroundFetchAvailable) {
      _backgroundFetch = BackgroundFetch(store, repositories, operations)
        ..start();
    }
  }

  void dispose() {
    _backgroundFetch?.dispose();
    repositories.dispose();
    store.dispose();
  }
}
