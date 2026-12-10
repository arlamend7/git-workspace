import '../data/accounts/workspace_account_repository.dart';
import '../data/storage/memory_workspace_storage.dart';
import '../domains/accounts/contracts/account_repository.dart';
import '../domains/storage/contracts/workspace_storage.dart';
import '../features/git_operations/branches.dart';
import '../features/git_operations/synchronize.dart';
import '../features/repositories/clone.dart';
import '../domains/repositories/contracts/repository_discovery.dart';
import '../domains/repositories/services/repositories.dart';
import '../features/settings/folders_section.dart';
import '../domains/storage/services/workspace_store.dart';

/// Owns the application services and the adapters supplied to each entry point.
final class WorkspaceDependencies {
  WorkspaceDependencies({
    WorkspaceStorage? storage,
    required RepositoryDiscovery discovery,
    this.clone,
    this.chooseDirectory,
    this.synchronize,
    this.branches,
  }) : store = WorkspaceStore(storage ?? MemoryWorkspaceStorage()) {
    accounts = WorkspaceAccountRepository(store);
    repositories = Repositories(store, discovery);
  }

  final WorkspaceStore store;
  late final AccountRepository accounts;
  late final Repositories repositories;
  final CloneRepository? clone;
  final ChooseDirectory? chooseDirectory;
  final SynchronizeOperations? synchronize;
  final BranchOperations? branches;

  Future<void> initialize() async {
    await store.load();
    await repositories.refresh();
  }

  void dispose() {
    repositories.dispose();
    store.dispose();
  }
}
