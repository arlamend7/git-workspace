import 'package:material_ui/material_ui.dart';
import 'package:route_definer/material.dart';

import '../app/workspace_dependencies.dart';
import '../domains/accounts/models/git_account.dart';
import '../domains/repositories/contracts/clone_repository.dart';
import '../domains/repositories/models/checkout.dart';
import '../features/settings/settings_page.dart';
import '../presentation/containers/main/workspace_shell.dart';
import '../presentation/views/accounts/forms/account_editor.dart';
import '../presentation/views/accounts/pages/accounts_page.dart';
import '../presentation/views/repositories/modals/branches_dialog.dart';
import '../presentation/views/repositories/modals/clone_dialog.dart';
import '../presentation/views/repositories/modals/synchronize_dialog.dart';
import '../presentation/views/repositories/pages/repositories_page.dart';
import '../presentation/views/repositories/widgets/repository_action_menu.dart';
import 'workspace_tab.dart';

class WorkspaceNavigation {
  WorkspaceNavigation(this.dependencies);

  final WorkspaceDependencies dependencies;

  late final RouteDefinerRouter router = createMaterialRouter(
    routes: [
      RouteDefiner<void>.simple(
        path: '/',
        builder: (context) => _buildTab(context, WorkspaceTab.accounts),
      ),
      for (final tab in WorkspaceTab.values)
        RouteDefiner<void>.simple(
          path: tab.path,
          builder: (context) => _buildTab(context, tab),
        ),
      RouteDefiner<void>.simple(
        path: '/accounts/new',
        builder: (_) => AccountEditor(accounts: dependencies.accounts),
      ),
      RouteDefiner<void>(
        path: '/accounts/:id/edit',
        builder: (_, route) => _editAccount(route.uriParams?['id'] ?? ''),
      ),
      if (dependencies.clone case final clone?)
        RouteDefiner<void>.simple(
          path: '/repositories/clone',
          builder: (_) => _buildClone(clone),
        ),
    ],
  );

  Widget _buildTab(BuildContext context, WorkspaceTab tab) => WorkspaceShell(
    tab: tab,
    onSelected: (selected) => router.go(selected.path),
    child: switch (tab) {
      WorkspaceTab.accounts => AccountsPage(
        accounts: dependencies.accounts,
        globalGitIdentity: dependencies.globalGitIdentity,
        onAdd: () => router.push<void>('/accounts/new'),
        onEdit: _openAccount,
      ),
      WorkspaceTab.repositories => _buildRepositories(context),
      WorkspaceTab.settings => SettingsPage(
        store: dependencies.store,
        chooseDirectory: dependencies.chooseDirectory,
        onFoldersChanged: dependencies.repositories.refresh,
      ),
    },
  );

  void _openAccount(GitAccount account) {
    router.push<void>('/accounts/${account.id}/edit');
  }

  Widget _editAccount(String id) {
    final account = dependencies.accounts.find(id);
    if (account != null) {
      return AccountEditor(accounts: dependencies.accounts, account: account);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Account unavailable')),
      body: Center(
        child: TextButton(
          onPressed: () => router.go(WorkspaceTab.accounts.path),
          child: const Text('Back to accounts'),
        ),
      ),
    );
  }

  Widget _buildRepositories(BuildContext context) => RepositoriesPage(
    repositories: dependencies.repositories,
    onClone: dependencies.clone == null
        ? null
        : () => router.push<void>('/repositories/clone'),
    actions: {
      if (dependencies.branches != null)
        RepositoryAction.branches: (repo) => _openBranches(context, repo),
      if (dependencies.synchronize != null) ...{
        RepositoryAction.synchronize: (repo) => _openSynchronize(context, repo),
        RepositoryAction.fetch: (repo) => _openSynchronize(context, repo),
        RepositoryAction.pull: (repo) =>
            _openSynchronize(context, repo, mode: SyncMode.pull),
      },
    },
  );

  Widget _buildClone(CloneRepository clone) => Scaffold(
    body: Center(
      child: CloneDialog(
        clone: (request) async {
          final result = await clone(request);
          await dependencies.repositories.register(result);
          return result;
        },
        chooseDirectory: dependencies.chooseDirectory,
        initialDestination: dependencies.store.get<String>('cloneDestination'),
      ),
    ),
  );

  void _openSynchronize(
    BuildContext context,
    Checkout checkout, {
    SyncMode mode = SyncMode.fetch,
  }) {
    final operations = dependencies.synchronize;
    if (operations == null) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SynchronizeDialog(
        checkout: checkout,
        operations: operations,
        onCompleted: dependencies.repositories.refreshAfterGitOperation,
        initialMode: mode,
      ),
    );
  }

  void _openBranches(BuildContext context, Checkout checkout) {
    final operations = dependencies.branches;
    if (operations == null) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BranchesDialog(
        checkout: checkout,
        operations: operations,
        onChanged: dependencies.repositories.refreshAfterGitOperation,
      ),
    );
  }
}
