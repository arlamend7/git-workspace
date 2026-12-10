import 'package:material_ui/material_ui.dart';
import 'package:route_definer/material.dart';

import '../features/accounts/account_editor.dart';
import '../features/accounts/accounts.dart';
import '../features/accounts/accounts_page.dart';
import '../features/git_operations/branches.dart';
import '../features/git_operations/branches_dialog.dart';
import '../features/git_operations/synchronize.dart';
import '../features/git_operations/synchronize_dialog.dart';
import '../features/repositories/clone.dart';
import '../features/repositories/clone_dialog.dart';
import '../features/repositories/repositories.dart';
import '../features/repositories/repositories_page.dart';
import '../features/repositories/repository_action_menu.dart';
import '../features/settings/folders_section.dart';
import '../features/settings/settings_page.dart';
import '../platform/storage/workspace_store.dart';
import '../routes/app_routes.dart';

class WorkspaceApp extends StatefulWidget {
  const WorkspaceApp({
    this.storage,
    this.clone,
    this.chooseDirectory,
    this.synchronize,
    this.branches,
    this.discovery = const MemoryDiscovery(),
    super.key,
  });

  final WorkspaceStorage? storage;
  final CloneRepository? clone;
  final ChooseDirectory? chooseDirectory;
  final SynchronizeOperations? synchronize;
  final BranchOperations? branches;
  final RepositoryDiscovery discovery;

  @override
  State<WorkspaceApp> createState() => _WorkspaceAppState();
}

class _WorkspaceAppState extends State<WorkspaceApp> {
  late final store = WorkspaceStore(widget.storage ?? MemoryWorkspaceStorage());
  late final accounts = Accounts(store);
  late final repositories = Repositories(store, widget.discovery);
  late final _load = _initialize();

  Future<void> _initialize() async {
    await store.load();
    await repositories.refresh();
  }

  void _openSynchronize(
    BuildContext context,
    Checkout checkout, {
    SyncMode mode = SyncMode.fetch,
  }) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SynchronizeDialog(
        checkout: checkout,
        operations: widget.synchronize!,
        onCompleted: repositories.refreshAfterGitOperation,
        initialMode: mode,
      ),
    );
  }

  void _openBranches(BuildContext context, Checkout checkout) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BranchesDialog(
        checkout: checkout,
        operations: widget.branches!,
        onChanged: repositories.refreshAfterGitOperation,
      ),
    );
  }

  late final RouteDefinerRouter _router = buildRoutes(
    (context, tab) => WorkspaceShell(
      tab: tab,
      child: tab == WorkspaceTab.accounts
          ? AccountsPage(
              accounts: accounts,
              onAdd: () => _router.push<void>('/accounts/new'),
              onEdit: (account) =>
                  _router.push<void>('/accounts/${account.id}/edit'),
            )
          : tab == WorkspaceTab.repositories
          ? RepositoriesPage(
              repositories: repositories,
              actions: {
                if (widget.branches != null)
                  RepositoryAction.branches: (repo) =>
                      _openBranches(context, repo),
                if (widget.synchronize != null) ...{
                  RepositoryAction.synchronize: (repo) =>
                      _openSynchronize(context, repo),
                  RepositoryAction.fetch: (repo) =>
                      _openSynchronize(context, repo),
                  RepositoryAction.pull: (repo) =>
                      _openSynchronize(context, repo, mode: SyncMode.pull),
                },
              },
              onClone: widget.clone == null
                  ? null
                  : () => _router.push<void>('/repositories/clone'),
            )
          : SettingsPage(
              store: store,
              chooseDirectory: widget.chooseDirectory,
              onFoldersChanged: repositories.refresh,
            ),
    ),
    dialogs: [
      if (widget.clone != null)
        RouteDefiner<void>.simple(
          path: '/repositories/clone',
          builder: (_) => Scaffold(
            body: Center(
              child: CloneDialog(
                clone: (request) async {
                  final result = await widget.clone!(request);
                  await repositories.register(result);
                  return result;
                },
                chooseDirectory: widget.chooseDirectory,
                initialDestination: store.get<String>('cloneDestination'),
              ),
            ),
          ),
        ),
      RouteDefiner<void>.simple(
        path: '/accounts/new',
        builder: (_) => AccountEditor(accounts: accounts),
      ),
      RouteDefiner<void>(
        path: '/accounts/:id/edit',
        builder: (_, route) {
          final account = accounts.find(route.uriParams?['id'] ?? '');
          return account == null
              ? Scaffold(
                  appBar: AppBar(title: const Text('Account unavailable')),
                  body: Center(
                    child: TextButton(
                      onPressed: () => _router.go('/accounts'),
                      child: const Text('Back to accounts'),
                    ),
                  ),
                )
              : AccountEditor(accounts: accounts, account: account);
        },
      ),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    repositories.dispose();
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _load,
    builder: (context, loading) {
      if (loading.hasError) {
        return const MaterialApp(
          home: Scaffold(
            body: Center(
              child: Text(
                'Could not load workspace data. Check the app data folder and restart.',
              ),
            ),
          ),
        );
      }
      if (loading.connectionState != ConnectionState.done) {
        return const MaterialApp(
          home: Scaffold(body: Center(child: CircularProgressIndicator())),
        );
      }
      return ListenableBuilder(
        listenable: store,
        builder: (_, _) => _buildApp(),
      );
    },
  );

  Widget _buildApp() => MaterialApp.router(
    title: 'Git Workspace',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xfff19148)),
    ),
    darkTheme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xfff19148),
        brightness: Brightness.dark,
      ),
    ),
    themeMode: ThemeMode.values.byName(store.get<String>('theme') ?? 'system'),
    routerConfig: _router.config,
  );
}

class WorkspaceShell extends StatelessWidget {
  const WorkspaceShell({required this.tab, required this.child, super.key});

  final WorkspaceTab tab;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Git Workspace')),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NavigationBar(
          selectedIndex: tab.index,
          onDestinationSelected: (index) {
            if (index != tab.index) {
              RouteDefinerRouter.of(context)
                  .go(WorkspaceTab.values[index].path);
            }
          },
          destinations: [
            for (final section in WorkspaceTab.values)
              NavigationDestination(
                icon: Icon(section.icon),
                label: section.label,
              ),
          ],
        ),
        Expanded(child: child),
      ],
    ),
  );
}
